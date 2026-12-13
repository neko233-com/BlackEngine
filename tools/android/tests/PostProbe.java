package com.blackengine.player;

import android.content.Context;
import android.util.Log;
import java.io.File;
import java.io.FileOutputStream;
import java.io.IOException;
import java.nio.ByteBuffer;
import java.nio.channels.FileChannel;
import static android.opengl.GLES30.*;

/** Only the disposable offline post APK stages these calls. No shader or pixel math here. */
final class PostProbe {
    private static ByteBuffer rgba;
    private static int next;

    // One file per frame, in draw order: scene, scene + particles, final framebuffer.
    static void sample(Context context, long frame, int width, int height, int phase) {
        if (frame != 8 && frame != 24) return;
        long size = (long)width * height * 4;
        if (width <= 0 || height <= 0 || size > 32L * 1024 * 1024 ||
                next != (frame == 8 ? 0 : 3) + phase || phase < 0 || phase > 2)
            throw new IllegalStateException("Unexpected post probe surface or sample order");
        if (rgba == null) rgba = ByteBuffer.allocateDirect((int)size);
        if (rgba.capacity() != size) throw new IllegalStateException("Post probe resized");
        rgba.clear();
        glReadPixels(0, 0, width, height, GL_RGBA, GL_UNSIGNED_BYTE, rgba);
        int error = glGetError();
        if (error != GL_NO_ERROR) throw new IllegalStateException("Post probe GLES error " + error);
        File dir = context.getExternalFilesDir(null);
        if (dir == null) throw new IllegalStateException("No app-specific external storage");
        File file = new File(dir, "post-" + frame + ".rgba");
        try {
            if ((phase == 0 && !file.createNewFile()) || file.length() != phase * size)
                throw new IOException("Unexpected existing probe data");
            try (FileOutputStream stream = new FileOutputStream(file, true)) {
                FileChannel channel = stream.getChannel();
                rgba.rewind();
                while (rgba.hasRemaining()) channel.write(rgba);
            }
        } catch (IOException e) { throw new IllegalStateException("Post probe write failed", e); }
        ++next;
        if (phase == 2)
            Log.i("BlackEngine", "Post probe frame=" + frame + " size=" + width + "x" + height);
        if (next == 6) rgba = null;
    }
}
