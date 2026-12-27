package com.blackengine.player;

import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.Arrays;
import java.util.Base64;
import java.util.HashMap;
import java.util.Map;
import java.util.stream.Stream;
import static java.nio.charset.StandardCharsets.US_ASCII;

/** JVM contract tests use the same store, signatures and byte-level parsers as the APK. */
public final class BundleTest {
    private static int negative;
    private static Path fixture, parent;
    private static String key;
    private interface Action { void run() throws Exception; }

    private static void require(boolean pass, String reason) {
        if (!pass) throw new AssertionError(reason);
    }

    private static void reject(Action action) throws Exception {
        try { action.run(); }
        catch (IllegalArgumentException | SecurityException | IOException expected) {
            ++negative;
            return;
        }
        throw new AssertionError("invalid BE4 accepted");
    }

    private static BundleStore.Source source(String version) {
        return (path, limit) -> {
            require(path.matches("bundle[.]txt|[0-9a-f]{64}[.]be(cat|chunk)"), "untrusted path");
            byte[] data = Files.readAllBytes(fixture.resolve(version).resolve(path));
            require(data.length <= limit, "read limit");
            return data;
        };
    }

    private static BundleStore open(String scope) throws Exception {
        return new BundleStore(parent, scope, key, message -> {});
    }

    private static void malformedCatalogs() throws Exception {
        String hash = "a".repeat(64), rgb = "1".repeat(64), mesh = "2".repeat(64);
        String text = "BPK1:10000\nBE1:3:" + rgb + "\nBE2:216:" + mesh + "\nBE3:16:" + hash;
        require(new BundleStore.Catalog(text.getBytes(US_ASCII), "", true).speed == 0, "BPK1 compiled speed");
        for (String bad : new String[]{
                text + "\nBE4:24:" + hash, text + "\nBE5:024:" + hash, text + "\nBE5:20:" + hash,
                text + "\nBE5:25:" + hash, text + "\nBE5:6291460:" + hash, text + "\nBE5:262148:" + hash,
                text + "\nBE5:24:" + hash + "\nBE5:24:" + hash,
                "", text + "\n", text.replace("\n", "\r\n"), text.replace("BPK1", "BPK2"),
                text.replace("10000", "010"), text.replace("10000", "10001"), text.replace("10000", "-1"),
                text.replace("BE1:3", "BE1:03"), text.replace("BE1:3", "BE1:4"), text.replace("BE2:", "BE1:"),
                text.replace("216", "215"), text.replace("216", "217"), text.replace("216", "8650968"),
                text.replace("BE3:16", "BE3:15"), text.replace("BE3:16", "BE3:16777232"),
                text.replace("BE3:16", "BE3:262148"), text + "," + hash, text.replace(hash, "../bad"),
                text.replace(hash, hash.toUpperCase()), text + "\u0000", "0".repeat(8193)}) {
            reject(() -> new BundleStore.Catalog(bad.getBytes(US_ASCII)));
        }
        BundleStore.Catalog repeated = new BundleStore.Catalog(
                (text.replace("BE3:16", "BE3:524288") + "," + hash).getBytes(US_ASCII));
        Map<String,Integer> sizes = new HashMap<>();
        repeated.pin(sizes);
        require(sizes.size() == 3 && sizes.get(hash + ".bechunk") == BundleStore.CHUNK, "duplicate chunk reuse");
        reject(() -> new BundleStore.Catalog(text.replace(hash, rgb).getBytes(US_ASCII)).pin(new HashMap<>()));
    }

    public static void main(String[] args) throws Exception {
        fixture = Path.of(args[0]);
        parent = Files.createDirectory(fixture.resolve("cache"));
        key = Base64.getEncoder().encodeToString(Files.readAllBytes(fixture.resolve("public.der")));
        malformedCatalogs();

        BundleStore store = open("main");
        Path dir;
        try (Stream<Path> entries = Files.list(parent)) { dir = entries.findFirst().orElseThrow(); }
        String bucket = Files.readString(dir.resolve("bucket"));
        require(Integer.parseInt(bucket) < 10000, "bucket");
        for (String suffix : new String[]{".txt", ".becat", ".bechunk"}) {
            reject(() -> store.refresh((path, limit) -> {
                byte[] data = source("v1").fetch(path, limit);
                if (path.endsWith(".txt") && suffix.equals(".txt")) data[4] = '2'; // valid syntax, wrong signature
                else if (path.endsWith(suffix)) data[0] ^= 1;
                return data;
            }));
        }
        reject(() -> store.refresh((path, limit) -> new byte[193]));
        for (int delta : new int[]{-1,1}) {
            reject(() -> store.refresh((path, limit) -> {
                byte[] data = source("v1").fetch(path, limit);
                return path.endsWith(".bechunk") ? Arrays.copyOf(data, data.length + delta) : data;
            }));
        }

        store.refresh(source("v1"));
        require(store.next().index.version == 1 && !Files.exists(dir.resolve("active.bpk")), "no early activation");
        store.reject(store.next()); // simulated GPU resource failure
        require(store.next() == null && !Files.exists(dir.resolve("active.bpk")), "rejected GPU payload");
        store.refresh(source("v1"));
        store.commit(store.next());
        require(store.next().color == 0xB0FF55, "wrong tint");
        byte[] v1 = Files.readAllBytes(dir.resolve("active.bpk"));
        Path orphan = dir.resolve("9".repeat(64) + ".bechunk");
        Files.write(orphan, new byte[BundleStore.CHUNK]);
        reject(() -> store.refresh((path, limit) -> {
            if (limit == 64284) throw new IOException("simulated missing final part");
            return source("v2").fetch(path, limit);
        }));
        require(!Files.exists(orphan), "collector missed orphan");
        require(Arrays.equals(v1, Files.readAllBytes(dir.resolve("active.bpk"))), "torn generation");

        BundleStore resumed = open("main");
        require(resumed.next().index.version == 1 && Files.readString(dir.resolve("bucket")).equals(bucket), "offline floor");
        require(open("other").next() == null, "cross-source cache");
        resumed.refresh((path, limit) -> {
            if (path.endsWith(".bechunk")) require(limit == 64284, "redownloaded a verified chunk");
            return source("v2").fetch(path, limit);
        });
        resumed.commit(resumed.next());
        resumed.clean();
        try (Stream<Path> chunks = Files.list(dir)) {
            Path[] paths = chunks.filter(file -> file.toString().endsWith(".bechunk")).toArray(Path[]::new);
            long bytes = 0;
            for (Path file : paths) bytes += Files.size(file);
            require(paths.length == 6 && bytes < BundleStore.BUDGET, "cache budget or collection");
        }
        reject(() -> resumed.refresh(source("v1")));
        reject(() -> resumed.refresh(source("conflict")));
        reject(() -> resumed.refresh(source("broken")));
        reject(() -> resumed.refresh(source("malformed")));
        if (resumed.next().audio.version != 2 || open("main").next().audio.frames[0] != 72000) {
            throw new AssertionError("audio not restored after malformed signed generation");
        }
        resumed.refresh(source("held"));
        require(resumed.next().index.version == 2, "ignored rollout");
        Path tint = dir.resolve(UpdateManifest.sha256(new byte[]{0x2c,(byte)0xe3,(byte)0xff}) + ".bechunk");
        Files.write(tint, new byte[3]);
        BundleStore repair = open("main");
        require(repair.next() == null, "loaded corrupt offline data");
        reject(() -> repair.refresh(source("v1")));
        reject(() -> repair.refresh(source("conflict")));
        repair.refresh((path, limit) -> {
            if (path.endsWith(".bechunk")) require(limit == 3, "same-version repair downloaded intact chunk");
            return source("v2").fetch(path, limit);
        });
        repair.commit(repair.next());
        require(open("main").next().color == 0x2CE3FF, "repair");
        repair.refresh(source("rollback"));
        repair.commit(repair.next());
        require(open("main").next().color == 0xB0FF55 && repair.next().index.version == 5 && repair.next().audio == null, "signed rollback");
        System.out.println("Android BE4 publisher, resume, GPU reject, cache GC, repair, rollout, rollback and "
                + negative + " negative cases passed");
    }
}
