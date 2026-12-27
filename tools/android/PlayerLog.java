package com.blackengine.player;

import android.content.Context;
import android.os.Process;
import java.io.File;
import java.io.IOException;
import java.time.ZonedDateTime;
import java.time.format.DateTimeFormatter;
import java.util.concurrent.ArrayBlockingQueue;
import java.util.concurrent.ThreadPoolExecutor;
import java.util.concurrent.TimeUnit;

/** Private diagnostics: only known event IDs and integer counters enter this queue.
 * Never mirror arbitrary logcat lines, Throwable details, URLs, paths or user strings. */
final class PlayerLog {
    enum Event {
        CREATE, RESUME, PAUSE, DESTROY, VULKAN_READY, AUDIO_UNAVAILABLE,
        UPDATE_REJECTED, CACHE_RESTORED, BUNDLE_ACTIVE, TINT_ACTIVE,
        MESH_ACTIVE, TEXTURE_ACTIVE, AUDIO_ACTIVE, GPU_REJECTED
    }

    private static final ThreadPoolExecutor writer = new ThreadPoolExecutor(
            0,1,15,TimeUnit.SECONDS,new ArrayBlockingQueue<>(256),
            r -> new Thread(r,"BlackEngine-Log"),new ThreadPoolExecutor.DiscardPolicy());
    private static volatile RollingLog sink;

    static synchronized void start(Context context) {
        if (sink == null) {
            try {
                File dir = new File(context.getNoBackupFilesDir(),"logs");
                sink = new RollingLog(dir, Process.myPid());
            } catch (RuntimeException ignored) { return; }
        }
        info(Event.CREATE,1);
    }

    static void info(Event event,int value) { enqueue(false,event,value); }
    static void warn(Event event,int value) { enqueue(true,event,value); }

    private static void enqueue(boolean warning,Event event,int value) {
        RollingLog target = sink;
        if (target == null) return;
        long millis = System.currentTimeMillis();
        try {
            writer.execute(() -> {
                try {
                    ZonedDateTime time = java.time.Instant.ofEpochMilli(millis).atZone(java.time.ZoneId.systemDefault());
                    target.append(time.toLocalDate(),time.format(DateTimeFormatter.ISO_OFFSET_DATE_TIME) +
                            (warning ? " W " : " I ") + event.name() + " value=" + value);
                } catch (IOException | RuntimeException ignored) {
                    // Storage failure is never a reason to fail a frame or an update.
                }
            });
        } catch (RuntimeException ignored) { /* diagnostics are best effort */ }
    }
}
