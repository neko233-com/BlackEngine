package com.blackengine.player;

import android.opengl.GLES30;
import android.os.Debug;
import android.util.JsonWriter;
import android.util.Log;
import java.io.BufferedWriter;
import java.io.File;
import java.io.FileOutputStream;
import java.io.IOException;
import java.io.OutputStreamWriter;
import java.nio.charset.StandardCharsets;
import javax.microedition.khronos.opengles.GL10;

/** Only staged into a unique local test APK, never the regular player. */
public final class FrameActivity extends PlayerActivity {
    private static final int WARMUP = 120, N = PlayerConfig.MEASURE_FRAMES;
    private final long[] pacing = new long[N], cpu = new long[N], pss = new long[3];
    private int callback, width, height, nextReset = 360;
    private int changes, resets, pickups, pressed, terminal, submitted;
    private long last, begin, startStep;
    private volatile boolean interrupted;
    private String renderer;

    @Override protected void onPause() {
        interrupted = true;
        super.onPause();
    }

    @Override public void onSurfaceChanged(GL10 gl, int w, int h) {
        super.onSurfaceChanged(gl,w,h);
        if (callback != 0 && (width != w || height != h)) interrupted = true;
        width = w;
        height = h;
    }

    // Drive the normal input latch at simulation-step boundaries. The renderer
    // still decides the actual number of ticks from its wall-clock accumulator.
    private int input() {
        long step = game.steps;
        if (step >= nextReset || (PlayerConfig.SPRITES && game.poses[2] != 0)) {
            nextReset = (int)step + 360;
            return PlayerGame.RESET;
        }
        int phase = (int)(step % 180) / 45;
        switch (phase) {
            case 0: return PlayerGame.RIGHT | (PlayerConfig.SPRITES ? 0 : PlayerGame.PICKUP);
            case 1: return PlayerGame.BACK | (PlayerConfig.SPRITES ? 0 : PlayerGame.CW);
            case 2: return PlayerGame.LEFT;
            default: return PlayerGame.FORWARD | (PlayerConfig.SPRITES ? 0 : PlayerGame.CCW);
        }
    }

    @Override public void onDrawFrame(GL10 gl) {
        final long now = System.nanoTime();
        int sample = callback++ - WARMUP;
        if (interrupted && sample <= N) throw new IllegalStateException("Interrupted measurement");
        if (sample == 0) {
            if (!getIntent().getBooleanExtra("beProbe",false)) throw new IllegalStateException("Verification launch required");
            renderer = GLES30.glGetString(GLES30.GL_RENDERER);
            startStep = game.steps;
            begin = now;
        }
        if (sample > 0 && sample <= N) {
            pacing[sample-1] = now-last;
            if (now <= last) throw new IllegalStateException("Nonmonotone frame clock");
        }
        last = now;
        if (sample == 0 || sample == N/2 || sample == N) {
            int i = sample == 0 ? 0 : sample == N ? 2 : 1;
            pss[i] = Debug.getPss()*1024L;
            if (pss[i] <= 0) throw new IllegalStateException("PSS unavailable");
        }
        if (sample == N) {
            game.pointers(0);
            if (GLES30.glGetError() != GLES30.GL_NO_ERROR) throw new IllegalStateException("GLES error");
            writeReport(now-begin);
        }
        if (sample >= N) { super.onDrawFrame(gl); return; }
        game.pointers(input());
        float x=game.poses[4], z=game.poses[6], score=game.poses[1];
        long start = Debug.threadCpuTimeNanos();
        super.onDrawFrame(gl);
        if (sample < 0) return;
        cpu[sample] = Debug.threadCpuTimeNanos()-start;
        if (game.ticks > 0) {
            ++submitted;
            if (game.buttons != 0) ++pressed;
            if ((game.buttons & PlayerGame.RESET) != 0) ++resets;
            if (game.poses[4] != x || game.poses[6] != z) ++changes;
            if (!PlayerConfig.SPRITES && game.poses[1] > score) ++pickups;
            if (PlayerConfig.SPRITES && game.poses[2] != 0) ++terminal;
        }
    }

    private void writeReport(long duration) {
        if (submitted < 60 || changes < 30 || pressed < 60 || resets == 0 ||
                (!PlayerConfig.SPRITES && pickups == 0) || terminal > submitted/10) {
            throw new IllegalStateException("No active simulation: ticks=" + submitted + " moved=" + changes +
                    " pressed=" + pressed + " resets=" + resets + " pickups=" + pickups);
        }
        File dir=getExternalFilesDir(null);
        if (dir==null) throw new IllegalStateException("No private external storage");
        File tmp = new File(dir,"frames.tmp");
        try (JsonWriter out = new JsonWriter(new BufferedWriter(new OutputStreamWriter(
                new FileOutputStream(tmp),StandardCharsets.UTF_8)))) {
            out.beginObject();
            out.name("format").value("be.frame/1");
            out.name("platform").value("android");
            out.name("template").value(PlayerConfig.SPRITES ? "demo2d" : "demo3d");
            out.name("applicationId").value(getPackageName());
            out.name("renderer").value(renderer);
            out.name("width").value(width);
            out.name("height").value(height);
            out.name("frames").value(N);
            out.name("warmup").value(WARMUP);
            out.name("durationMs").value(duration / 1e6);
            out.name("timing").value("GLSurfaceView callback start-to-start (System.nanoTime), includes pacing, swaps and two PSS reads; not display or GPU time");
            out.name("samplesMs").beginArray();
            for (long t : pacing) out.value(t/1e6);
            out.endArray();
            out.name("memoryKind").value("Android Debug.getPss process PSS in bytes at warmup, midpoint, end");
            out.name("memoryBytes").beginArray();
            for (long b : pss) out.value(b);
            out.endArray();
            out.name("evidence").value(PlayerConfig.SPRITES ? "garden.png" : "islands.png");
            out.name("cpuTiming").value("GL thread CPU in PlayerActivity.onDrawFrame; excludes swap and sampler");
            out.name("cpuMs").beginArray();
            for (long t : cpu) out.value(t/1e6);
            out.endArray();
            out.name("steps").value(game.steps-startStep);
            out.name("activeFrames").value(submitted);
            out.name("movingFrames").value(changes);
            out.name("pressedFrames").value(pressed);
            out.name("terminalFrames").value(terminal);
            out.name("resets").value(resets);
            out.name("pickups").value(pickups);
            out.name("finalState").value(game.state());
            out.endObject();
        } catch (IOException ex) { throw new IllegalStateException("Probe write failed",ex); }
        if (interrupted || !tmp.renameTo(new File(dir,"frames.json"))) throw new IllegalStateException("Cannot finalize measurement");
        Log.i("BlackEngine","Frame probe complete: samples=" + N + " moved=" + changes + " resets=" + resets +
                " pickups=" + pickups + " " + game.state());
    }
}
