package com.blackengine.player;

import java.nio.ByteBuffer;
import java.nio.ByteOrder;

/** Prepared Vulkan instance stream. The longer-lived Wang emitter belongs to PlayerGame. */
class ParticleBatch {
    static native int mode(long game);
    static native long create(long game);
    static native long candidate(long fx, int[] settings);
    static native int space(long fx);
    static native void destroy(long fx);
    static native boolean advance(long fx, int ticks, int buttons, int speed, float frame);
    static native int snapshot(long fx, ByteBuffer rows);
    private static native int draw(ByteBuffer rows, int count, boolean canvas, float[] vp, int width,
                                   int height, float yaw, ByteBuffer output);
    static native long tick(long fx);
    static native long hash(long fx);

    private static final int MAX = 4096;
    static final int ROW_BYTES = MAX * 7 * Float.BYTES;
    // Render projects and depth-sorts 40-byte records, then compacts to 32 bytes per instance.
    // Only one prepared stream can be in use; the pending game owns raw rows only.
    private final ByteBuffer data = ByteBuffer.allocateDirect(MAX * 40).order(ByteOrder.nativeOrder());

    final int prepare(ByteBuffer rows, int entries, boolean canvas, float[] vp, int w, int h, float yaw) {
        if (entries == 0) return 0;
        int count = draw(rows,entries,canvas,vp,w,h,yaw,data);
        if (count < 0 || count > MAX) throw new IllegalStateException("Invalid particle stream");
        return count;
    }

    final void render(int count, boolean canvas, long device) {
        if (count > 0) Vulkan.particles(device,data,count,canvas);
    }
}
