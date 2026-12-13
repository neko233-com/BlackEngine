package com.blackengine.player;

import java.nio.file.Files;
import java.nio.ByteBuffer;
import java.nio.ByteOrder;
import java.nio.file.Path;
import java.nio.charset.StandardCharsets;
import java.security.GeneralSecurityException;
import java.util.Arrays;
import java.util.Base64;

/** Independent JVM check of the exact verifier embedded in the APK. */
public final class ManifestTest {
    private static int rejected;
    private interface Check { void run() throws Exception; }
    private static void reject(Check check) throws Exception {
        try { check.run(); }
        catch (SecurityException | GeneralSecurityException | IllegalArgumentException expected) { ++rejected; return; }
        throw new AssertionError("invalid asset accepted");
    }
    public static void main(String[] args) throws Exception {
        Path dir = Path.of(args[0]);
        String key = Base64.getEncoder().encodeToString(Files.readAllBytes(dir.resolve("public.der")));
        byte[] raw = Files.readAllBytes(dir.resolve("manifest.txt"));
        UpdateManifest valid = new UpdateManifest(raw, key, "BE1");
        if (valid.version != Integer.MAX_VALUE) throw new AssertionError("wrong version");
        byte[] color = Files.readAllBytes(dir.resolve(valid.digest + ".rgb"));
        if (valid.verifyColor(color) != 0x01FF80) throw new AssertionError("wrong RGB");
        String text = new String(raw, StandardCharsets.US_ASCII);
        for (String bad : new String[] {
            text + "\n", text.replace("BE1:", "BE1:0"),
            text.replace("2147483647", "2147483648"), text.replace("2147483647", "1"),
            text.substring(0, text.length() - 4) + (text.charAt(text.length() - 4) == 'A' ? "B" : "A")
                    + text.substring(text.length() - 3)
        }) {
            reject(() -> new UpdateManifest(bad.getBytes(StandardCharsets.US_ASCII), key, "BE1"));
        }
        reject(() -> valid.verifyColor(new byte[4]));
        color[2] ^= 1;
        reject(() -> valid.verifyColor(color));
        reject(() -> new UpdateManifest(raw, key, "BE2"));
        byte[] sceneManifest = Files.readAllBytes(dir.resolve("scene.txt"));
        UpdateManifest scene = new UpdateManifest(sceneManifest, key, "BE2");
        byte[] data = Files.readAllBytes(dir.resolve(scene.digest + ".bemesh"));
        if (scene.verifyScene(data).length != 21 + 32 * 33) throw new AssertionError("wrong geometry");
        data[0] ^= 1;
        reject(() -> scene.verifyScene(data));
        reject(() -> UpdateManifest.decodeScene(new byte[84]));
        reject(() -> UpdateManifest.decodeScene(new byte[217]));
        reject(() -> UpdateManifest.decodeScene(new byte[UpdateManifest.MAX_MESH_BYTES + 132]));
        ByteBuffer mesh = ByteBuffer.allocate(216).order(ByteOrder.LITTLE_ENDIAN);
        for (float bad : new float[] {Float.NaN, Float.POSITIVE_INFINITY, 16777216f, -16777216f}) {
            mesh.putFloat(0, bad);
            reject(() -> UpdateManifest.decodeScene(mesh.array()));
        }
        mesh.putFloat(0, 0);
        for (float bad : new float[] {-1, 1.5f}) {
            mesh.putFloat((21 + 6) * 4, bad);
            reject(() -> UpdateManifest.decodeScene(mesh.array()));
        }
        mesh.putFloat((21 + 6) * 4, 16777215f);
        mesh.putFloat((21 + 10) * 4, 2);
        reject(() -> UpdateManifest.decodeScene(mesh.array()));
        mesh.putFloat((21 + 10) * 4, 1);
        reject(() -> UpdateManifest.decodeScene(mesh.array()));
        mesh.putFloat((21 + 21) * 4, 1);
        mesh.putFloat((21 + 32) * 4, 1);
        float[] parsed = UpdateManifest.decodeScene(mesh.array());
        if (parsed[27] != 16777215f || parsed[31] != 1) throw new AssertionError("endian");
        byte[] texManifest = Files.readAllBytes(dir.resolve("texture.txt"));
        UpdateManifest texture = new UpdateManifest(texManifest, key, "BE3");
        reject(() -> new UpdateManifest(sceneManifest, key, "BE3"));
        reject(() -> new UpdateManifest(texManifest, key, "BE2"));
        byte[] tex = Files.readAllBytes(dir.resolve(texture.digest + ".betex"));
        UpdateManifest.Texture decoded = texture.verifyTexture(tex);
        if (decoded.version != 2 || 12 + 4 * decoded.width * decoded.height != tex.length) {
            throw new AssertionError("wrong texture");
        }
        tex[12] ^= 1;
        reject(() -> texture.verifyTexture(tex));
        reject(() -> new UpdateManifest.Texture(2, Arrays.copyOf(tex, tex.length - 1)));
        reject(() -> new UpdateManifest.Texture(2, Arrays.copyOf(tex, tex.length + 1)));
        reject(() -> new UpdateManifest.Texture(2, new byte[11]));
        tex[0] = 'A';
        reject(() -> new UpdateManifest.Texture(2, tex));
        byte[] header = ByteBuffer.allocate(12).order(ByteOrder.LITTLE_ENDIAN)
                .put("BTX1".getBytes(StandardCharsets.US_ASCII)).putInt(2048).putInt(2048).array();
        if (UpdateManifest.textureSize(header) != 16777228) throw new AssertionError("max BTX1 size");
        for (int dimension : new int[] {4, 8}) {
            for (int bad : new int[] {0, 2049, Integer.MAX_VALUE, -1, Integer.MIN_VALUE}) {
                byte[] invalid = header.clone();
                ByteBuffer.wrap(invalid).order(ByteOrder.LITTLE_ENDIAN).putInt(dimension, bad);
                reject(() -> UpdateManifest.textureSize(invalid));
            }
        }
        byte[] audioManifest = Files.readAllBytes(dir.resolve("audio.txt"));
        UpdateManifest audio = new UpdateManifest(audioManifest, key, "BE5");
        reject(() -> new UpdateManifest(audioManifest, key, "BE4"));
        reject(() -> new UpdateManifest(texManifest, key, "BE5"));
        byte[] bank = Files.readAllBytes(dir.resolve(audio.digest + ".beaudio"));
        UpdateManifest.Bank clips = audio.verifyAudio(bank);
        if (clips.version != 3 || clips.find(1) != 0 || clips.find(2) != 1 || clips.find(3) >= 0 ||
                clips.offsets[0] != 20 || clips.offsets[1] != 28 + 4 * clips.frames[0] ||
                clips.offsets[1] + clips.frames[1] * 4 != bank.length) throw new AssertionError("wrong BAK1 layout");
        bank[20] ^= 1;
        reject(() -> audio.verifyAudio(bank));
        for (int n : new int[]{0, 20, 23, 24, bank.length - 4, bank.length - 1, bank.length + 4, UpdateManifest.MAX_AUDIO_BYTES + 4}) {
            reject(() -> new UpdateManifest.Bank(3, Arrays.copyOf(bank, n)));
        }
        for (int[] bad : new int[][]{
                {0,0}, {4,44100}, {8,0}, {8,-1}, {8,1}, {8,3}, {8,65},
                {12,0}, {12,2}, {12,-1}, {16,0}, {16,-1}, {16,480001}, {16,Integer.MAX_VALUE},
                {clips.offsets[1]-8,1}, {clips.offsets[1]-8,65536}, {clips.offsets[1]-8,-1},
                {clips.offsets[1]-4,0}, {clips.offsets[1]-4,480001}}) {
            byte[] broken = bank.clone();
            ByteBuffer.wrap(broken).order(ByteOrder.LITTLE_ENDIAN).putInt(bad[0],bad[1]);
            reject(() -> new UpdateManifest.Bank(3, broken));
        }
        ByteBuffer tiny = ByteBuffer.allocate(24).order(ByteOrder.LITTLE_ENDIAN)
                .put("BAK1".getBytes(StandardCharsets.US_ASCII)).putInt(48000).putInt(1).putInt(1).putInt(1).putInt(0);
        if (new UpdateManifest.Bank(0,tiny.array()).frames[0] != 1) throw new AssertionError("minimum BAK1");
        System.out.println("Android BE1/BE2/BE3/BE5 verifier: four publisher vectors and " + rejected + " negative cases passed");
    }
}
