package com.blackengine.player;

import android.media.AudioAttributes;
import android.media.AudioFormat;
import android.media.AudioTrack;
import android.os.Handler;
import android.os.HandlerThread;
import android.os.SystemClock;
import java.util.ArrayList;
import java.util.concurrent.atomic.AtomicInteger;

/** One thread per resumed player. No device is opened until a cue is requested. */
final class PlayerAudio {
    private static final String TAG = "BlackEngine";
    private static final int LIMIT = 4;
    private final AtomicInteger slots = new AtomicInteger();
    private final ArrayList<Voice> playing = new ArrayList<>(LIMIT);
    private final HandlerThread thread = new HandlerThread("BlackEngine.audio");
    private final Handler handler;
    private final boolean probe;
    private volatile boolean closed;

    PlayerAudio(boolean probe) {
        this.probe = probe;
        thread.start();
        handler = new Handler(thread.getLooper());
    }

    // Capture the exact bank selected by the render thread, even across a simultaneous BE4 swap.
    void play(UpdateManifest.Bank bank, int cue) {
        if (closed || bank == null) return;
        int i = bank.find(cue);
        if (i < 0) return;
        if (slots.incrementAndGet() > LIMIT || !handler.post(() -> start(bank, i))) slots.decrementAndGet();
    }

    void close() {
        closed = true;
        handler.post(() -> {
            int count = playing.size();
            while (!playing.isEmpty()) playing.get(playing.size() - 1).finish();
            if (probe) GameLogger.i(TAG, "AudioTrack suspended released=" + count);
            thread.quit();
        });
    }

    private void start(UpdateManifest.Bank bank, int i) {
        AudioTrack track = null;
        boolean accepted = false;
        try {
            if (closed) return;
            int count = bank.frames[i] * 4;
            track = new AudioTrack.Builder()
                    .setAudioAttributes(new AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_GAME)
                            .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION).build())
                    .setAudioFormat(new AudioFormat.Builder().setSampleRate(48000)
                            .setChannelMask(AudioFormat.CHANNEL_OUT_STEREO)
                            .setEncoding(AudioFormat.ENCODING_PCM_16BIT).build())
                    .setTransferMode(AudioTrack.MODE_STATIC).setBufferSizeInBytes(count).build();
            // MODE_STATIC copies just this clip into device-owned memory. No running voice
            // points back into a replaced bank, and no stream write blocks the UI / RHI threads.
            if (track.write(bank.data, bank.offsets[i], count) != count
                    || track.setVolume(probe ? 0f : 1f) != AudioTrack.SUCCESS) {
                throw new IllegalStateException("cannot load PCM or set local gain");
            }
            if (closed) return;
            track.play();
            Voice voice = new Voice(track, bank.version, bank.ids[i], bank.frames[i]);
            playing.add(voice);
            accepted = true;
            if (probe) GameLogger.i(TAG, voice.tag + " gain=0");
            handler.postDelayed(voice, 16);
        } catch (RuntimeException error) {
            GameLogger.w(TAG, "AudioTrack device unavailable", error);
            PlayerLog.warn(PlayerLog.Event.AUDIO_UNAVAILABLE,0);
        } finally {
            if (!accepted) {
                if (track != null) release(track);
                slots.decrementAndGet();
            }
        }
    }

    private static void release(AudioTrack track) {
        try { track.release(); }
        catch (RuntimeException error) { GameLogger.w(TAG, "AudioTrack release failed", error); }
    }

    private final class Voice implements Runnable {
        final AudioTrack track;
        final int frames;
        final String tag;
        final long deadline;
        boolean advancing;

        Voice(AudioTrack track, int version, int cue, int frames) {
            this.track = track;
            this.frames = frames;
            tag = "AudioTrack v" + version + " cue=" + cue + " frames=" + frames;
            deadline = SystemClock.uptimeMillis() + frames / 48 + 2000;
        }

        @Override public void run() {
            if (closed) return;
            try {
                int head = track.getPlaybackHeadPosition();
                if (probe && !advancing && head > 0) {
                    advancing = true;
                    GameLogger.i(TAG, tag + " head=" + head);
                }
                if (head >= frames) {
                    if (probe) GameLogger.i(TAG, tag + " completed=" + head);
                } else if (SystemClock.uptimeMillis() < deadline) {
                    handler.postDelayed(this, Math.min(100, Math.max(16, (frames - head) / 48)));
                    return;
                } else GameLogger.w(TAG, tag + " playback timed out");
            } catch (RuntimeException error) {
                GameLogger.w(TAG, "AudioTrack playback failed", error);
            }
            finish();
        }

        void finish() {
            handler.removeCallbacks(this);
            playing.remove(this);
            release(track);
            slots.decrementAndGet();
        }
    }
}
