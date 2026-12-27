package com.blackengine.player;

import java.nio.ByteBuffer;
import java.nio.ByteOrder;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.Arrays;

/** Native Android loader BEM3 parity test: BE2 and BEM3 cooked fixtures decode identically. */
public final class Bem3LoaderTest {
    private static void check(boolean ok, String label) {
        if (!ok) throw new AssertionError(label);
    }

    public static void main(String[] args) throws Exception {
        Path be2 = Path.of(args[0]), bem3 = Path.of(args[1]);
        float[] a = UpdateManifest.decodeScene(Files.readAllBytes(be2), 64);
        float[] b = UpdateManifest.decodeScene(Files.readAllBytes(bem3), 64);
        check(Arrays.equals(a, b), "BE2/BEM3 fixture mismatch");
        check(a.length > 120 && (a.length - 120) % 33 == 0, "behavior fixture layout");

        // Synthetic 65537-triangle BEM3: below BE2 cap but unmistakably chunked.
        int triangles = 65537;
        int prefix = 21, chunks = 2, first = 65536, second = 1;
        int bytes = 24 + prefix * 4 + chunks * 4 + triangles * 132;
        byte[] data = new byte[bytes];
        ByteBuffer buf = ByteBuffer.wrap(data).order(ByteOrder.LITTLE_ENDIAN);
        buf.put((byte)'B'); buf.put((byte)'E'); buf.put((byte)'M'); buf.put((byte)'3');
        buf.putInt(4, 1); buf.putInt(8, 0); buf.putInt(12, chunks); buf.putInt(16, triangles);
        buf.putInt(20, 0);
        for (int i = 0; i < prefix; ++i) buf.putFloat(24 + i * 4, (float)(i + 1));
        int at = 24 + prefix * 4;
        buf.putInt(at, first); at += 4;
        for (int i = 0; i < first * 33; ++i) buf.putFloat(at + i * 4, i % 33 == 6 ? 16777215f : 0f);
        at += first * 132;
        buf.putInt(at, second); at += 4;
        for (int i = 0; i < second * 33; ++i) buf.putFloat(at + i * 4, i % 33 == 6 ? 16777215f : 0f);
        float[] big = UpdateManifest.decodeScene(data, 1);
        check(big.length == prefix + triangles * 33, "65537 triangle decode");
        check(Arrays.equals(big, UpdateManifest.bundledScene(new java.io.ByteArrayInputStream(data),
            data.length, UpdateManifest.sha256(data), 1)), "bundled BEM3 mismatch");

        byte[] bad = Arrays.copyOf(data, data.length);
        bad[4] = 2;
        boolean rejected = false;
        try { UpdateManifest.decodeScene(bad, 1); } catch (IllegalArgumentException e) { rejected = true; }
        check(rejected, "bad BEM3 version accepted");
        System.out.println("java-bem3-ok fixtures=" + (a.length - 120) / 33 + " big=" + triangles);
    }
}
