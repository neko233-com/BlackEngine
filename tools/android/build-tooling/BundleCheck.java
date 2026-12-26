// JDK 17 build tool. Never included in the Android host's source list.
import java.io.*;
import java.nio.*;
import java.nio.file.*;
import java.security.*;
import java.security.cert.*;
import java.security.spec.PKCS8EncodedKeySpec;
import java.util.*;
import java.util.jar.*;
import java.util.zip.*;
import jdk.security.jarsigner.JarSigner;

final class BundleCheck {
    static void require(boolean valid, String label) {
        if (!valid) throw new IllegalStateException(label);
    }

    // Input is the build's private staging directory, not an arbitrary uploaded ZIP.
    static X509Certificate sign(Path dir, Path target) throws Exception {
        var cf = CertificateFactory.getInstance("X.509");
        X509Certificate certificate;
        try (var in = Files.newInputStream(dir.resolve("dev.cer"))) {
            certificate = (X509Certificate) cf.generateCertificate(in);
        }
        var key = KeyFactory.getInstance("RSA").generatePrivate(
                new PKCS8EncodedKeySpec(Files.readAllBytes(dir.resolve("dev.pk8"))));
        var signer = new JarSigner.Builder(key, cf.generateCertPath(List.of(certificate)))
                .digestAlgorithm("SHA-256").signatureAlgorithm("SHA256withRSA").build();
        try (var src = new ZipFile(dir.resolve("unsigned.aab").toFile());
             var out = Files.newOutputStream(target, StandardOpenOption.CREATE_NEW)) {
            signer.sign(src, out);
        }
        return certificate;
    }

    static byte[] hash(ZipFile file, ZipEntry entry) throws Exception {
        var sha = MessageDigest.getInstance("SHA-256");
        try (var in = new DigestInputStream(file.getInputStream(entry), sha)) {
            // Reading to EOF triggers the JDK's JarVerifier, including for compressed entries.
            in.transferTo(OutputStream.nullOutputStream());
        }
        return sha.digest();
    }

    static void verifyElf(JarFile jar, JarEntry entry) throws IOException {
        byte[] bytes;
        try (var in = jar.getInputStream(entry)) {
            bytes = in.readAllBytes();
        }
        var elf = ByteBuffer.wrap(bytes).order(ByteOrder.LITTLE_ENDIAN);
        int machine = entry.getName().contains("/arm64-v8a/") ? 183 : 62;
        require(elf.getInt(0) == 0x464c457f && elf.get(4) == 2 && elf.get(5) == 1 &&
                elf.getShort(16) == 3 && elf.getShort(18) == machine && elf.getShort(54) == 56,
                "Invalid Android ELF64: " + entry.getName());
        int offset = Math.toIntExact(elf.getLong(32)), loads = 0;
        for (int i = 0; i < Short.toUnsignedInt(elf.getShort(56)); i++, offset += 56) {
            if (elf.getInt(offset) != 1) continue; // PT_LOAD
            long align = elf.getLong(offset + 48);
            require(align >= 16384 && Long.bitCount(align) == 1 &&
                    (elf.getLong(offset + 8) - elf.getLong(offset + 16)) % align == 0,
                    "Invalid native load alignment: " + entry.getName());
            loads++;
        }
        require(loads > 0, "No native segments");
    }

    public static void main(String[] args) throws Exception {
        boolean inspect = args[1].equals("inspect");
        Path dir = Path.of(args[0]), target = inspect ? dir : dir.resolve("signed.aab");
        X509Certificate signer = switch(args[1]) {
            case "development" -> sign(dir, target);
            case "verify", "inspect" -> null;
            default -> throw new IllegalArgumentException("Expected development, verify or inspect");
        };
        try (var jar = new JarFile(target.toFile(), true);
             var apk = inspect ? null : new ZipFile(dir.resolve("raw.apk").toFile())) {
            var expected = new HashMap<String,byte[]>();
            if (apk != null) for (var e : Collections.list(apk.entries())) {
                String name = e.getName();
                if (name.equals("AndroidManifest.xml") || name.equals("resources.arsc") || e.isDirectory()) continue;
                expected.put("base/" + (name.equals("classes.dex") ? "dex/classes.dex" : name), hash(apk, e));
            }
            var required = new HashSet<>(List.of("BundleConfig.pb","base/resources.pb",
                    "base/manifest/AndroidManifest.xml","base/dex/classes.dex","base/assets/player.identity.json",
                    "base/lib/x86_64/libblackengine.so","base/lib/arm64-v8a/libblackengine.so",
                    "base/lib/x86_64/libwang_embed.so","base/lib/arm64-v8a/libwang_embed.so"));
            var seen = new HashSet<String>();
            long total = 0;
            for (var e : Collections.list(jar.entries())) {
                String name = e.getName();
                require(seen.add(name), "Duplicate " + name);
                if (e.isDirectory() || name.matches("META-INF/(MANIFEST\\.MF|[A-Z0-9_-]+\\.(SF|RSA|DSA|EC))")) continue;
                require(e.getSize() >= 0 && e.getSize() <= (128L << 20) &&
                        (total += e.getSize()) <= (512L << 20), "Oversized bundle payload");
                byte[] digest = hash(jar, e);
                var codes = e.getCodeSigners();
                require(codes != null && codes.length == 1, "Unsigned or multiple signers: " + name);
                var leaf = (X509Certificate)codes[0].getSignerCertPath().getCertificates().get(0);
                if (signer == null) signer = leaf;
                require(signer.equals(leaf), "Mixed signing keys");
                if (name.startsWith("base/lib/")) {
                    require(name.matches("base/lib/(x86_64|arm64-v8a)/lib(blackengine|wang_embed)\\.so"), "Unexpected library");
                    verifyElf(jar, e);
                }
                if (name.endsWith(".dex")) {
                    require(name.equals("base/dex/classes.dex"), "Unexpected code");
                    try (var in = jar.getInputStream(e)) {
                        String dex = new String(in.readAllBytes(), java.nio.charset.StandardCharsets.ISO_8859_1);
                        require(dex.contains("Lcom/blackengine/player/PlayerActivity;") &&
                                !dex.contains("Lcom/blackengine/player/FrameActivity;") &&
                                !dex.contains("android/webkit/WebView"), "Invalid player code");
                    }
                }
                if (name.matches("(?i).*\\.(wasm|html?|m?js)")) throw new IOException("Web payload: " + name);
                if (!inspect && (name.startsWith("base/assets/") || name.startsWith("base/lib/") ||
                        name.startsWith("base/dex/") || name.startsWith("base/res/"))) {
                    require(Arrays.equals(expected.remove(name), digest), "Payload mismatch: " + name);
                }
                required.remove(name);
            }
            require(required.isEmpty() && expected.isEmpty() && signer != null,
                    "Incomplete bundle: " + required + " " + expected.keySet());
            // JarVerifier only sees entries that still exist; also catch a deleted signed asset.
            require(seen.containsAll(jar.getManifest().getEntries().keySet()), "Missing signed entry");
            signer.checkValidity();
            System.out.println("SIGNER_SHA256=" + HexFormat.of().formatHex(
                    MessageDigest.getInstance("SHA-256").digest(signer.getEncoded())));
        }
    }
}
