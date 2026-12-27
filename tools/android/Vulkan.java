package com.blackengine.player;

import android.content.res.AssetManager;
import android.os.Handler;
import android.os.HandlerThread;
import android.os.Process;
import android.view.Choreographer;
import android.view.Surface;
import android.view.SurfaceHolder;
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
    static native boolean begin(long ctx, int width, int height, int meshId, int textureId, float[] poses,
                                float ambient, float ratio, float angle, float tint, float lift, float fit, int indirect,
                                ByteBuffer sprites, int count);
    static native void particles(long ctx, ByteBuffer instances, int count, boolean canvas);
    static native void post(long ctx);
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
    private final SurfaceHolder holder;
    private Loop loop;
    private boolean closed;

    Vulkan(SurfaceHolder holder, Renderer renderer) {
        this.holder = holder;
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
        enqueue(() -> loop.resize(surface,width,height));
    }
    @Override public void surfaceDestroyed(SurfaceHolder holder) {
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
