package com.blackengine.player;

import java.io.File;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;

/** Test APK only. Never read logs from a different app or a persistent profile. */
final class LogProbe {
    static void start(final File privateDir) {
        new Thread(() -> {
            try {
                String summary = RollingLogTest.run(new File(privateDir,"rollover-test"));
                File dir = new File(privateDir,"logs");
                for (int i=0;i<100;++i) {
                    if (dir.isDirectory()) {
                        File[] logs = RollingLogTest.files(dir);
                        if (logs.length == 1 && logs[0].length() < 16384) {
                            String data = new String(Files.readAllBytes(logs[0].toPath()),StandardCharsets.UTF_8);
                            if (data.contains(" I CREATE ") && data.contains(" I RESUME ") && data.contains(" I VULKAN_READY ")) {
                                for (String entry : data.trim().split("\n")) {
                                    RollingLogTest.check(entry.matches("[0-9T.:+Z-]+ [IW] [A-Z_]+ value=-?[0-9]+"));
                                }
                                android.util.Log.i("BlackEngine","BELogProbe " + summary + " production=1");
                                return;
                            }
                        }
                    }
                    Thread.sleep(100);
                }
            } catch (Exception | AssertionError ignored) { /* no exception details */ }
            android.util.Log.e("BlackEngine","BELogProbe FAILED");
        },"log-probe").start();
    }
}
