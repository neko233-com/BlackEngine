package com.blackengine.player;

import java.math.BigInteger;
import java.nio.charset.StandardCharsets;
import java.nio.ByteBuffer;
import java.nio.ByteOrder;
import java.security.KeyFactory;
import java.security.MessageDigest;
import java.security.PublicKey;
import java.security.Signature;
import java.security.spec.X509EncodedKeySpec;
import java.util.Arrays;
import java.util.Base64;

/** BE1/BE2/BE3/BE4/BE5: the signed prefix binds the asset type, version and content digest. */
final class UpdateManifest {
    final int version;
    final String digest;

    static final int MAX_AUDIO_BYTES = 6291456;
    static final int MAX_TEXTURE_BYTES = 12 + 2048 * 2048 * 4;
    static final int MAX_BE2_BYTES = (21 + 33 * 65536) * 4;
    static final int MAX_MESH_BYTES = 138674680;
    static final int BEM3_MAX_TRIANGLES = 1048576;

    UpdateManifest(byte[] raw, String key, String kind) throws Exception {
        this(raw, key, kind, "");
    }

    UpdateManifest(byte[] raw, String key, String kind, String applicationId) throws Exception {
        if (raw.length == 0 || raw.length > 192) throw new IllegalArgumentException("invalid manifest length");
        String text = new String(raw, StandardCharsets.US_ASCII);
        if (!text.matches(kind + ":[1-9][0-9]{0,9}:[0-9a-f]{64}:[A-Za-z0-9+/]{86}==")) {
            throw new IllegalArgumentException("invalid manifest");
        }
        String[] fields = text.split(":");
        version = Integer.parseInt(fields[1]);
        digest = fields[2];
        PublicKey pub = KeyFactory.getInstance("EC").generatePublic(
                new X509EncodedKeySpec(Base64.getDecoder().decode(key)));
        if (!verifyPrefix(pub,applicationId,raw,text.lastIndexOf(':'),fields[3])) {
            throw new SecurityException("invalid signature v" + version);
        }
    }

    static boolean verifyPrefix(PublicKey pub, String applicationId, byte[] raw, int length, String encoding)
            throws Exception {
        Signature verifier = Signature.getInstance("SHA256withECDSA");
        verifier.initVerify(pub);
        if (!applicationId.isEmpty()) {
            verifier.update(("BEP1:" + applicationId + ":").getBytes(StandardCharsets.US_ASCII));
        }
        verifier.update(raw,0,length);
        byte[] signature = Base64.getDecoder().decode(encoding);
        return Base64.getEncoder().encodeToString(signature).equals(encoding) && verifier.verify(der(signature));
    }

    static String sha256(byte[] bytes) throws Exception {
        StringBuilder hash = new StringBuilder();
        for (byte b : MessageDigest.getInstance("SHA-256").digest(bytes)) {
            hash.append(Integer.toHexString((b & 255) | 256).substring(1));
        }
        return hash.toString();
    }

    void verifyDigest(byte[] bytes) throws Exception {
        if (!digest.equals(sha256(bytes))) throw new SecurityException("asset digest");
    }

    int verifyColor(byte[] rgb) throws Exception {
        if (rgb.length != 3) throw new IllegalArgumentException("RGB length");
        verifyDigest(rgb);
        return (rgb[0] & 255) << 16 | (rgb[1] & 255) << 8 | (rgb[2] & 255);
    }

    static final class Bank {
        final int version;
        final byte[] data;
        final int[] ids, offsets, frames;

        Bank(int version, byte[] data) {
            if (data.length < 24 || data.length > MAX_AUDIO_BYTES || data.length % 4 != 0) {
                throw new IllegalArgumentException("BAK1 length");
            }
            ByteBuffer bytes = ByteBuffer.wrap(data).order(ByteOrder.LITTLE_ENDIAN);
            if (bytes.getInt() != 0x314B4142 || bytes.getInt() != 48000) throw new IllegalArgumentException("BAK1 format");
            int count = bytes.getInt();
            if (count < 1 || count > 64) throw new IllegalArgumentException("BAK1 clip count");
            this.version = version;
            this.data = data;
            ids = new int[count];
            offsets = new int[count];
            frames = new int[count];
            for (int i = 0; i < count; ++i) {
                if (bytes.remaining() < 8) throw new IllegalArgumentException("BAK1 clip header");
                int id = bytes.getInt(), size = bytes.getInt();
                if (id > 65535 || (i == 0 ? id != 1 : id <= ids[i - 1])) throw new IllegalArgumentException("BAK1 cue");
                if (size < 1 || size > 480000 || size > bytes.remaining() / 4) throw new IllegalArgumentException("BAK1 frames");
                ids[i] = id;
                offsets[i] = bytes.position();
                frames[i] = size;
                bytes.position(bytes.position() + 4 * size);
            }
            if (bytes.hasRemaining()) throw new IllegalArgumentException("BAK1 trailing bytes");
        }

        int find(int cue) { return Arrays.binarySearch(ids, cue); }
    }

    Bank verifyAudio(byte[] data) throws Exception {
        verifyDigest(data);
        return new Bank(version, data);
    }

    static final class Texture {
        final int version, width, height, layers;
        final byte[] data;

        Texture compatible(boolean sprites) {
            if (sprites && (width != 512 || height != 512 || layers != 1))
                throw new IllegalArgumentException("sprite atlas must be BTX1 512x512");
            return this;
        }

        Texture(int version, byte[] data) {
            this(version, data, false);
        }

        Texture(int version, byte[] data, boolean embedded) {
            if (data.length < 12 || data.length != textureSize(data, embedded)) throw new IllegalArgumentException("texture length");
            ByteBuffer header = ByteBuffer.wrap(data).order(ByteOrder.LITTLE_ENDIAN);
            this.version = version;
            this.width = width(header);
            this.height = height(header);
            this.layers = layers(header);
            this.data = data;
        }
    }

    private static int width(ByteBuffer h) { return h.get(3) == '1' ? h.getInt(4) : h.getShort(4) & 65535; }
    private static int height(ByteBuffer h) { return h.get(3) == '1' ? h.getInt(8) : h.getShort(6) & 65535; }
    private static int layers(ByteBuffer h) { return h.get(3) == '1' ? 1 : h.getInt(8); }

    static int textureSize(byte[] header) {
        return textureSize(header,false);
    }

    static int textureSize(byte[] header, boolean embedded) {
        boolean astc = embedded && header.length >= 12 && header[2] == 'A' && header[3] == '4';
        if (header.length < 12 || header[0] != 'B' || header[1] != 'T'
                || (!astc && (header[2] != 'X' || (header[3] != '1' && header[3] != '2')))) {
            throw new IllegalArgumentException("texture magic");
        }
        ByteBuffer h = ByteBuffer.wrap(header).order(ByteOrder.LITTLE_ENDIAN);
        int w = width(h), height = height(h), depth = layers(h);
        if (w < 1 || height < 1 || w > 2048 || height > 2048
                || depth < (header[3] == '2' ? 2 : 1) || depth > 64 || (long)w * height * depth > 4194304L) {
            throw new IllegalArgumentException("texture dimensions");
        }
        return 12 + depth * (astc ? ((w+3)/4)*((height+3)/4)*16 : w*height*4);
    }

    Texture verifyTexture(byte[] data) throws Exception {
        verifyDigest(data);
        return new Texture(version, data);
    }

    float[] verifyScene(byte[] data) throws Exception {
        verifyDigest(data);
        // Any independently updated texture may later be replaced with a one-layer image.
        return decodeScene(data, 1);
    }

    // Length and digest are bound into the signed APK alongside the scene. A missing,
    // stale or malformed asset must fail the build profile, never fall back to a demo.
    static float[] bundledScene(java.io.InputStream source, int size, String expected, int layers) throws Exception {
        if (size < 216 || size > MAX_MESH_BYTES)
            throw new IllegalArgumentException("bundled scene length");
        byte[] data = new byte[size];
        new java.io.DataInputStream(source).readFully(data);
        if (source.read() != -1 || !expected.equals(sha256(data))) throw new SecurityException("bundled scene digest");
        return decodeScene(data, layers);
    }

    static float[] decodeScene(byte[] data) { return decodeScene(data, 64); }

    static float[] decodeScene(byte[] data, int layers) {
        if (data.length > MAX_MESH_BYTES || data.length < 216) {
            throw new IllegalArgumentException("triangle count");
        }
        boolean bem3 = data[0] == 66 && data[1] == 69 && data[2] == 77 && data[3] == 51;
        float[] values;
        if (bem3) {
            values = decodeBem3(data);
        } else {
            if (data.length > MAX_BE2_BYTES || (data.length - 21 * 4) % (33 * 4) != 0) {
                throw new IllegalArgumentException("triangle count");
            }
            values = new float[data.length / 4];
            ByteBuffer.wrap(data).order(ByteOrder.LITTLE_ENDIAN).asFloatBuffer().get(values);
        }
        validateScene(values, layers);
        return values;
    }

    private static int u32(ByteBuffer buffer, int offset) {
        return buffer.getInt(offset);
    }

    private static float[] decodeBem3(byte[] data) {
        if (data.length < 24) throw new IllegalArgumentException("short BEM3");
        ByteBuffer buffer = ByteBuffer.wrap(data).order(ByteOrder.LITTLE_ENDIAN);
        if (u32(buffer, 4) != 1) throw new IllegalArgumentException("BEM3 version");
        int flags = u32(buffer, 8), chunks = u32(buffer, 12), triangles = u32(buffer, 16);
        if ((flags != 0 && flags != 1) || u32(buffer, 20) != 0 ||
            chunks < 1 || chunks > 65536 || triangles < 1 || triangles > BEM3_MAX_TRIANGLES) {
            throw new IllegalArgumentException("BEM3 header");
        }
        int prefix = flags == 1 ? 120 : 21;
        int headerBytes = 24 + prefix * 4;
        if (data.length < headerBytes + chunks * 4 + triangles * 132) {
            throw new IllegalArgumentException("short BEM3");
        }
        float[] values = new float[prefix + triangles * 33];
        buffer.position(24);
        buffer.asFloatBuffer().get(values, 0, prefix);
        int at = headerBytes, done = 0;
        for (int c = 0; c < chunks; ++c) {
            int count = u32(buffer, at);
            at += 4;
            if (count < 1 || count > 65536 || done + count > triangles) {
                throw new IllegalArgumentException("BEM3 chunk");
            }
            buffer.position(at);
            buffer.asFloatBuffer().get(values, prefix + done * 33, count * 33);
            at += count * 132;
            done += count;
        }
        if (done != triangles || at != data.length || (values[21] == -16777216f) != (flags == 1)) throw new IllegalArgumentException("BEM3 length");
        return values;
    }

    // The same validation runs for the AOT geometry and every network or cached scene.
    static void validateScene(float[] values, int layers) {
        if (values.length <= 21 || values.length > MAX_MESH_BYTES / 4) {
            throw new IllegalArgumentException("triangle count");
        }
        PlayerBehavior.validate(values);
        int start = PlayerBehavior.vertexStart(values);
        if ((values.length - start) % 33 != 0 || (values.length - start) / 33 > BEM3_MAX_TRIANGLES) {
            throw new IllegalArgumentException("triangle count");
        }
        for (int i = 0; i < values.length; ++i) {
            if (i >= 21 && i < start) continue;
            float v = values[i];
            if (!Float.isFinite(v) || Math.abs(v) > 16777215f) throw new IllegalArgumentException("float range");
            if (i < 21 || (i == 21 && start == 120)) continue;
            int offset = (i - start) % 11;
            if (offset == 6 && (v < 0 || v != (int)v)) throw new IllegalArgumentException("albedo");
            if (offset != 10) continue;
            int raw = (int)v;
            int actor = raw >>> 10;
            int code = raw & 1023;
            if (raw != v || actor > 16 || (actor != 0 && code < 256)) {
                throw new IllegalArgumentException("actor binding");
            }
            if ((code > 1 && code < 256) || code > 515) {
                throw new IllegalArgumentException("material code");
            }
            if ((i - start) % 33 != 10 && v != values[i - 11]) {
                throw new IllegalArgumentException("inconsistent triangle binding");
            }
            int layer = code <= 1 ? code : (code - 256) / 4;
            if (layer > layers) throw new IllegalArgumentException("missing material layer");
        }
    }

    // Android's SHA256withECDSA accepts ASN.1 DER, not the wire P1363 pair.
    private static byte[] der(byte[] signature) {
        byte[] r = new BigInteger(1, Arrays.copyOfRange(signature, 0, 32)).toByteArray();
        byte[] s = new BigInteger(1, Arrays.copyOfRange(signature, 32, 64)).toByteArray();
        byte[] seq = new byte[r.length + s.length + 6];
        seq[0] = 48;
        seq[1] = (byte)(seq.length - 2);
        seq[2] = 2;
        seq[3] = (byte)r.length;
        System.arraycopy(r, 0, seq, 4, r.length);
        seq[4 + r.length] = 2;
        seq[5 + r.length] = (byte)s.length;
        System.arraycopy(s, 0, seq, 6 + r.length, s.length);
        return seq;
    }
}
