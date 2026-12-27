package com.blackengine.player;

import android.content.res.AssetManager;
import android.os.Build;
import android.os.Handler;
import android.os.HandlerThread;
import android.os.Process;
import android.view.Choreographer;
import android.view.Display;
import android.view.Surface;
import android.view.SurfaceHolder;
import android.view.SurfaceView;
import java.nio.ByteBuffer;
import java.util.concurrent.ExecutionException;
import java.util.concurrent.FutureTask;
import java.util.concurrent.TimeUnit;
import java.util.concurrent.TimeoutException;

/** SurfaceHolder delegates to a single persistent device and presentation owner. */
final class Vulkan implements SurfaceHolder.Callback {
    static native long open(Surface surface, AssetManager assets, boolean sprites, boolean particles,
                            boolean post, boolean probe);
    static native String name(long ctx);
    static native void close(long ctx);
    static native int mesh(long ctx, float[] mesh, int start);
    static native int texture(long ctx, int w, int h, int layers, byte[] pixels, int offset);
    static native void release(long ctx, int id);
    static native long drawableSize(long ctx,int width,int height);
    static native boolean begin(long ctx, int width, int height, int meshId, int textureId, float[] poses,
                                float ambient, float ratio, float angle, float tint, float lift, float fit, int indirect,
                                ByteBuffer sprites, int count, float[] camera);
    static native void particles(long ctx, ByteBuffer instances, int count, boolean canvas);
    static native void post(long ctx);
    static native void postPresentation(long ctx, int[] values);
    static native void read(long ctx, int x, int y, int w, int h, ByteBuffer out);
    static native void end(long ctx);

    interface Renderer {
        void openSurface(Surface surface);
        void onSurfaceChanged(int w, int h);
        void onDrawFrame(long frameTimeNanos);
        void pauseFrames();
        void closeSurface();
        void closeSession();
    }

    interface Clock {
        void request(Choreographer.FrameCallback callback);
        void cancel(Choreographer.FrameCallback callback);
    }

    // All transitions, including callback cancellation, occur on the RHI looper.
    // Keep the Wang session alive when Android replaces only the native window.
    static final class Loop implements Choreographer.FrameCallback {
        private final Thread owner = Thread.currentThread();
        private final Renderer renderer;
        private final Clock clock;
        private Surface surface;
        private int width, height;
        private boolean resumed, opened, pending, stopped;

        Loop(Renderer renderer, Clock clock) {
            this.renderer = renderer;
            this.clock = clock;
        }

        private void checkOwner() {
            if (Thread.currentThread() != owner) throw new IllegalStateException("Wrong Vulkan owner");
        }

        // On a terminal device error discard the unfinished command buffer.
        // Preserve the triggering exception even when teardown also fails.
        private void fail(Throwable failure) {
            try { shutdown(); }
            catch (RuntimeException | Error cleanup) { failure.addSuppressed(cleanup); }
        }

        private void schedule() {
            if (stopped || !resumed || pending || width <= 0 || height <= 0) return;
            if (!opened) {
                opened = true;
                try {
                    renderer.openSurface(surface);
                    renderer.onSurfaceChanged(width,height);
                } catch (RuntimeException | Error failure) {
                    fail(failure);
                    throw failure;
                }
            }
            pending = true;
            clock.request(this);
        }

        private void cancel() {
            if (pending) clock.cancel(this);
            pending = false;
        }

        @Override public void doFrame(long time) {
            checkOwner();
            if (!pending) return;
            pending = false;
            try { renderer.onDrawFrame(time); }
            catch (RuntimeException | Error failure) { fail(failure); throw failure; }
            schedule();
        }

        void resize(Surface next, int w, int h) {
            checkOwner();
            if (stopped) return;
            if (w <= 0 || h <= 0) { detach(); return; }
            if (opened && surface != next) detach();
            surface = next;
            width = w;
            height = h;
            if (opened) {
                try { renderer.onSurfaceChanged(w,h); }
                catch (RuntimeException | Error failure) { fail(failure); throw failure; }
            }
            schedule();
        }

        void resume() {
            checkOwner();
            if (stopped) return;
            resumed = true;
            schedule();
        }

        void pause() {
            checkOwner();
            if (!resumed) return;
            resumed = false;
            cancel();
            renderer.pauseFrames();
        }

        void detach() {
            checkOwner();
            cancel();
            surface = null;
            width = height = 0;
            if (opened) {
                opened = false;
                renderer.closeSurface();
            }
        }

        void shutdown() {
            checkOwner();
            if (stopped) return;
            stopped = true;
            resumed = false;
            try { detach(); }
            finally { renderer.closeSession(); }
        }
    }

    private final HandlerThread thread = new HandlerThread("BE-RHI", Process.THREAD_PRIORITY_DISPLAY);
    private final Handler handler;
    private final SurfaceView view;
    private final SurfaceHolder holder;
    private final boolean verification;
    private Loop loop;
    private boolean closed;
    private Surface votedSurface;
    private float votedRate;

    Vulkan(SurfaceView view, Renderer renderer, boolean verification) {
        this.view = view;
        this.holder = view.getHolder();
        this.verification = verification;
        thread.start();
        handler = new Handler(thread.getLooper());
        enqueue(() -> {
            Choreographer clock = Choreographer.getInstance();
            loop = new Loop(renderer,new Clock() {
                public void request(Choreographer.FrameCallback frame) { clock.postFrameCallback(frame); }
                public void cancel(Choreographer.FrameCallback frame) { clock.removeFrameCallback(frame); }
            });
        });
        holder.addCallback(this);
    }

    static float fasterSameResolution(float best, int width, int height,
                                      int modeWidth, int modeHeight, float modeRate) {
        return modeWidth == width && modeHeight == height && Float.isFinite(modeRate)
                && modeRate > best ? modeRate : best;
    }

    // Keep Choreographer and Vulkan FIFO in charge of frame delivery. This
    // vote lets Android select a faster display mode, including on API 35.
    // Only consider modes at the display's current physical resolution.
    private void requestDisplayRate(Surface surface) {
        if (Build.VERSION.SDK_INT < 30 || !surface.isValid()) return;
        float rate = 60f;
        if (!verification) {
            Display display = view.getDisplay();
            if (display == null) return;
            Display.Mode active = display.getMode();
            int width = active.getPhysicalWidth(), height = active.getPhysicalHeight();
            rate = fasterSameResolution(0f,width,height,width,height,active.getRefreshRate());
            for (Display.Mode mode : display.getSupportedModes()) {
                rate = fasterSameResolution(rate,width,height,mode.getPhysicalWidth(),
                        mode.getPhysicalHeight(),mode.getRefreshRate());
            }
        }
        if (rate == 0f || (surface == votedSurface && rate == votedRate)) return;
        try {
            if (Build.VERSION.SDK_INT >= 31) {
                surface.setFrameRate(rate,Surface.FRAME_RATE_COMPATIBILITY_DEFAULT,
                        Surface.CHANGE_FRAME_RATE_ONLY_IF_SEAMLESS);
            } else surface.setFrameRate(rate,Surface.FRAME_RATE_COMPATIBILITY_DEFAULT);
        } catch (IllegalArgumentException | IllegalStateException unavailable) {
            // A simultaneous surface replacement or an unsupported vote
            // leaves the system's existing presentation cadence in effect.
            return;
        }
        votedSurface = surface;
        votedRate = rate;
    }

    void enqueue(Runnable task) {
        if (!closed && !handler.post(task)) throw new IllegalStateException("Vulkan owner exited");
    }

    // A Surface may become invalid immediately after surfaceDestroyed returns.
    // Wait through interruption; the RHI never waits for a UI callback.
    private void barrier(Runnable task) {
        if (Thread.currentThread() == thread) { task.run(); return; }
        FutureTask<Void> done = new FutureTask<>(task,null);
        if (!handler.post(done)) throw new IllegalStateException("Vulkan owner exited");
        boolean interrupted = false;
        try {
            while (true) {
                try { done.get(250,TimeUnit.MILLISECONDS); return; }
                catch (InterruptedException e) { interrupted = true; }
                catch (TimeoutException e) {
                    if (!thread.isAlive()) throw new IllegalStateException("Vulkan owner exited",e);
                }
                catch (ExecutionException e) { throw new IllegalStateException("Vulkan lifecycle failure",e.getCause()); }
            }
        } finally {
            if (interrupted) Thread.currentThread().interrupt();
        }
    }

    @Override public void surfaceCreated(SurfaceHolder holder) {
        // Wait for the first surfaceChanged with a valid pixel size.
    }
    @Override public void surfaceChanged(SurfaceHolder holder, int format, int width, int height) {
        Surface surface = holder.getSurface();
        if (!closed && width > 0 && height > 0) requestDisplayRate(surface);
        enqueue(() -> loop.resize(surface,width,height));
    }
    @Override public void surfaceDestroyed(SurfaceHolder holder) {
        votedSurface = null;
        if (!closed) barrier(() -> loop.detach());
    }

    void resume() { enqueue(() -> loop.resume()); }
    void pause() { if (!closed) barrier(() -> loop.pause()); }

    void shutdown() {
        if (closed) return;
        closed = true;
        holder.removeCallback(this);
        try { barrier(() -> loop.shutdown()); }
        finally {
            thread.quitSafely();
            boolean interrupted = false;
            while (thread.isAlive()) {
                try { thread.join(); }
                catch (InterruptedException e) { interrupted = true; }
            }
            if (interrupted) Thread.currentThread().interrupt();
        }
    }
}
