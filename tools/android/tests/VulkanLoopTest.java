package com.blackengine.player;

import android.view.Choreographer;
import android.view.Surface;
import java.util.concurrent.FutureTask;

/** Host JVM test. Only android.jar's callback type is needed; no device or native window. */
public final class VulkanLoopTest implements Vulkan.Clock, Vulkan.Renderer {
    private static void require(boolean condition) {
        if (!condition) throw new AssertionError("Vulkan lifecycle invariant");
    }

    private final Thread rhi = Thread.currentThread();
    private final Vulkan.Loop loop = new Vulkan.Loop(this,this);
    private Choreographer.FrameCallback pending;
    private int opens, closes, sessions, draws, pauses, resizes, width, height;
    private long last;
    private boolean fail, failDraw;

    @Override public void request(Choreographer.FrameCallback callback) {
        require(Thread.currentThread() == rhi && pending == null && opens == closes + 1);
        pending = callback;
    }
    @Override public void cancel(Choreographer.FrameCallback callback) {
        require(Thread.currentThread() == rhi && pending == callback);
        pending = null;
    }
    @Override public void openSurface(Surface ignored) {
        require(Thread.currentThread() == rhi && opens == closes);
        ++opens;
        if (fail) throw new IllegalStateException("test open");
    }
    @Override public void onSurfaceChanged(int w, int h) {
        require(Thread.currentThread() == rhi && opens == closes + 1 && w > 0 && h > 0);
        ++resizes;
        width = w;
        height = h;
    }
    @Override public void onDrawFrame(long time) {
        require(Thread.currentThread() == rhi && opens == closes + 1 && time > last);
        require(pending == null && width > 0 && height > 0);
        if (failDraw) throw new IllegalStateException("test draw");
        last = time;
        ++draws;
    }
    @Override public void pauseFrames() {
        require(Thread.currentThread() == rhi && pending == null);
        ++pauses;
    }
    @Override public void closeSurface() {
        require(Thread.currentThread() == rhi && pending == null && opens == closes + 1);
        ++closes;
    }
    @Override public void closeSession() {
        require(Thread.currentThread() == rhi && opens == closes && sessions == 0);
        ++sessions;
    }

    private void tick(long time) {
        Choreographer.FrameCallback frame = pending;
        require(frame != null);
        pending = null;
        frame.doFrame(time);
    }

    private Vulkan.Loop exercise() {
        loop.resize(null,1080,1920);
        require(pending == null && opens == 0);
        loop.resume();
        loop.resume();
        require(opens == 1 && resizes == 1 && width == 1080 && height == 1920);
        tick(1);
        loop.resize(null,1440,2560);
        require(opens == 1 && resizes == 2 && width == 1440 && height == 2560);
        tick(2);
        loop.pause();
        loop.pause();
        loop.doFrame(3);
        require(pauses == 1 && pending == null && draws == 2);
        loop.resume();
        tick(4);
        loop.detach();
        loop.doFrame(5);
        require(pending == null && draws == 3 && opens == closes && sessions == 0);
        for (int cycle = 0; cycle < 100; ++cycle) {
            loop.resize(null,1080,1920);
            for (int i = 0; i < 60; ++i) tick(6L + 60L * cycle + i);
            loop.resize(null,0,0);
            require(pending == null && opens == closes && sessions == 0);
        }
        loop.resize(null,1080,1920);
        loop.shutdown();
        loop.detach();
        loop.shutdown();
        loop.resume();
        loop.resize(null,1440,2560);
        require(sessions == 1 && pending == null && opens == 102 && opens == closes && draws == 6003);
        System.out.println("Vulkan loop PASS surfaces="+opens+" draws="+draws+" closes="+closes);
        return loop;
    }

    private void drawFailure() {
        loop.resume();
        loop.resize(null,1080,1920);
        failDraw = true;
        try { tick(1); throw new AssertionError("failed draw accepted"); }
        catch (IllegalStateException error) { require("test draw".equals(error.getMessage())); }
        require(pending == null && opens == 1 && closes == 1 && sessions == 1);
    }

    private void failure() {
        fail = true;
        loop.resume();
        try { loop.resize(null,1080,1920); throw new AssertionError("failed open accepted"); }
        catch (IllegalStateException error) { require("test open".equals(error.getMessage())); }
        loop.shutdown();
        require(pending == null && opens == 1 && closes == 1 && sessions == 1);
    }

    public static void main(String[] args) throws Exception {
        require(Vulkan.fasterSameResolution(60f,1920,1080,1920,1080,120f) == 120f);
        require(Vulkan.fasterSameResolution(120f,1920,1080,1920,1080,144f) == 144f);
        require(Vulkan.fasterSameResolution(144f,1920,1080,1280,720,240f) == 144f);
        require(Vulkan.fasterSameResolution(144f,1920,1080,1920,1080,Float.NaN) == 144f);
        require(Vulkan.fasterSameResolution(144f,1920,1080,1920,1080,60f) == 144f);
        FutureTask<Vulkan.Loop> run = new FutureTask<>(() -> {
            new VulkanLoopTest().failure();
            new VulkanLoopTest().drawFailure();
            return new VulkanLoopTest().exercise();
        });
        Thread thread = new Thread(run,"BE-RHI-test");
        thread.start();
        Vulkan.Loop finished = run.get();
        thread.join();
        try { finished.resume(); throw new AssertionError("worker affinity lost"); }
        catch (IllegalStateException expected) { require(expected.getMessage().contains("owner")); }
    }
}
