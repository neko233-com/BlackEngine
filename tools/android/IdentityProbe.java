package com.blackengine.player;

import android.content.Context;
import android.content.pm.PackageInfo;
import android.content.pm.PackageManager;
import android.util.AtomicFile;
import android.util.Base64;
import android.util.Log;
import java.io.File;
import java.io.FileNotFoundException;
import java.io.FileOutputStream;
import java.io.IOException;
import java.nio.charset.StandardCharsets;

/** Explicit device verification only. No identifiers from hardware or user accounts. */
final class IdentityProbe {
    static void report(Context context) {
        try {
            PackageManager pm = context.getPackageManager();
            String name = context.getPackageName();
            PackageInfo app = pm.getPackageInfo(name, 0);
            String label = pm.getApplicationLabel(app.applicationInfo).toString();
            File root = context.getNoBackupFilesDir();
            // Same app-private parent as BE1-5. No install/upgrade may replace this sentinel.
            AtomicFile file = new AtomicFile(new File(root, "identity.probe"));
            boolean restored = true;
            byte[] marker;
            try {
                marker = file.readFully();
            } catch (FileNotFoundException missing) {
                restored = false;
                FileOutputStream out = file.startWrite();
                try {
                    out.write((name + ":" + app.versionCode).getBytes(StandardCharsets.UTF_8));
                    file.finishWrite(out);
                } catch (IOException error) {
                    file.failWrite(out);
                    throw error;
                }
                marker = file.readFully();
            }
            String value = new String(marker, StandardCharsets.UTF_8);
            if (!value.startsWith(name + ":")) throw new IOException("Foreign app data");
            int first = Integer.parseInt(value.substring(name.length()+1));
            Log.i("BlackEngine", "Android identity package=" + name + " version=" + app.versionName +
                    " build=" + app.versionCode + " uid=" + app.applicationInfo.uid +
                    " directory=" + root.getAbsolutePath() + " firstBuild=" + first + " restored=" + restored +
                    " title64=" + Base64.encodeToString(label.getBytes(StandardCharsets.UTF_8), Base64.NO_WRAP));
        } catch (IOException | PackageManager.NameNotFoundException e) {
            throw new IllegalStateException("Android identity probe failed",e);
        }
    }
}
