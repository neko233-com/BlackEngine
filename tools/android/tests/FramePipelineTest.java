package com.blackengine.player;

import java.nio.ByteBuffer;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.TimeUnit;
import static com.blackengine.player.FramePipeline.Mode.*;

/** Headless host ownership test. No Android stubs, JNI library or Vulkan device. */
public final class FramePipelineTest {
    private static void require(boolean pass) {
        if (!pass) throw new AssertionError("Android frame ownership violation");
    }
    private static void await(CountDownLatch gate) {
        try { require(gate.await(3, TimeUnit.SECONDS)); }
        catch (InterruptedException error) { throw new AssertionError(error); }
    }

    private final Thread rhi = Thread.currentThread();
    private Thread game, render;
    private int version, ticks;
    private final CountDownLatch logicEntered = new CountDownLatch(1);
    private final CountDownLatch renderEntered = new CountDownLatch(1);
    private boolean checkOverlap;

    private final class Slot extends FramePipeline.Frame {
        final ByteBuffer snapshot = ByteBuffer.allocateDirect(8);
        boolean captureOnly;
        int result;

        @Override public void run() {
            require(Thread.currentThread() == game);
            if (!captureOnly) {
                if (checkOverlap) {
                    logicEntered.countDown();
                    await(renderEntered);
                }
                ++ticks;
            }
            snapshot.putInt(0, version);
            snapshot.putInt(4, ticks);
        }

        @Override void prepare() {
            if (render == null) render = Thread.currentThread();
            require(Thread.currentThread() == render);
            if (checkOverlap) {
                renderEntered.countDown();
                await(logicEntered);
            }
            require(snapshot.getInt(0) == version);
            result = snapshot.getInt(4);
        }
    }

    private void verify(FramePipeline.Mode mode) {
        FramePipeline pipeline = new FramePipeline(mode);
        Slot next = new Slot(), other = new Slot();
        try {
            pipeline.game(() -> game = Thread.currentThread());
            require((game == rhi) == (mode == SOLO));
            for (int i = 0; i < 2400; ++i) {
                pipeline.awaitGame();
                if (i % 173 == 0) {
                    // Simulate replacing the resource generation, resize and resume.
                    pipeline.invalidate();
                    pipeline.game(() -> { require(Thread.currentThread() == game); ++version; });
                }
                checkOverlap = i == 0 && mode != SOLO;
                boolean exact = i % 71 == 7;
                next.captureOnly = false;
                if (pipeline.needsSeed()) other.captureOnly = true;
                Slot ready = (Slot)pipeline.produce(next,other,exact);
                require((render == rhi) == (mode != SPLIT));
                require((render == game) == (mode == SOLO));
                require(ready.result == (mode == SOLO || exact ? i+1 : i));
                require(Thread.currentThread() == rhi);
                Slot swap = next;
                next = other;
                other = swap;
            }
            pipeline.invalidate();
            require(ticks == 2400);
            for (int i = 0; i < 2; ++i) {
                final boolean failGame = i == 0;
                FramePipeline.Frame fault = new FramePipeline.Frame() {
                    public void run() { if (failGame) throw new IllegalStateException("logic"); }
                    void prepare() { throw new IllegalStateException("render"); }
                };
                try { pipeline.produce(fault,other,true); throw new AssertionError("missing error"); }
                catch (IllegalStateException failure) {
                    require(failure.getMessage().equals(failGame ? "logic" : "render"));
                }
            }
            // Reuse after failure. Close must drain the final submitted tick.
            next.captureOnly = false;
            other.captureOnly = true;
            pipeline.produce(next,other,false);
        } finally {
            pipeline.close(() -> { require(Thread.currentThread() == game); require(ticks == 2401); });
        }
        pipeline.close(() -> { throw new AssertionError("double close"); });
        require(game == rhi || !game.isAlive());
        require(render == rhi || !render.isAlive());
        try { pipeline.game(() -> {}); throw new AssertionError("dispatch after close"); }
        catch (IllegalStateException expected) { /* terminal */ }
        System.out.println(mode+" frames=2401 game="+game.getName()+" render="+render.getName()+" rhi="+rhi.getName());
    }

    public static void main(String[] args) {
        long six = 6L << 30;
        require(FramePipeline.select(1,six,false) == SOLO);
        require(FramePipeline.select(2,0,true) == PAIRED);
        require(FramePipeline.select(5,six,false) == PAIRED);
        require(FramePipeline.select(6,six-1,false) == PAIRED);
        require(FramePipeline.select(6,six,true) == PAIRED);
        require(FramePipeline.select(6,six,false) == SPLIT);
        for (FramePipeline.Mode mode : FramePipeline.Mode.values())
            new FramePipelineTest().verify(mode);
    }
}
