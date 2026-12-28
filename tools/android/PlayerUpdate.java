package com.blackengine.player;

import android.content.Context;
import android.util.AtomicFile;
import java.io.ByteArrayOutputStream;
import java.io.DataInputStream;
import java.io.File;
import java.io.FileInputStream;
import java.io.FileNotFoundException;
import java.io.FileOutputStream;
import java.io.InputStream;
import java.net.HttpURLConnection;
import java.net.URL;
import java.util.concurrent.Executors;
import java.util.concurrent.ScheduledExecutorService;
import java.util.concurrent.ScheduledFuture;
import java.util.concurrent.TimeUnit;
import javax.net.ssl.HttpsURLConnection;

final class PlayerUpdate {
    static volatile BundleStore store;
    static volatile int color = -1;
    static volatile Scene scene;
    static volatile UpdateManifest.Texture texture;
    static volatile UpdateManifest.Bank audio;
    static final class Scene {
        final int version;
        final float[] data;
        final boolean restored;
        Scene(int version, float[] data, boolean restored) {
            this.version = version;
            this.data = data;
            this.restored = restored;
        }
    }

    private static final ScheduledExecutorService worker = Executors.newSingleThreadScheduledExecutor();
    private static final Feed tint = new Feed("BE1", "manifest.txt", ".rgb", 3);
    private static final Feed geometry = new Feed("BE2", "scene.txt", ".bemesh", UpdateManifest.MAX_MESH_BYTES);
    private static final Feed detail = new Feed("BE3", "texture.txt", ".betex", UpdateManifest.MAX_TEXTURE_BYTES);
    private static final Feed cues = new Feed("BE5", "audio.txt", ".beaudio", UpdateManifest.MAX_AUDIO_BYTES);
    private ScheduledFuture<?> pending;
    // Hold simulation, not the UI, only during the initial local descriptor check.
    private volatile boolean recovering = PlayerConfig.GAME && PlayerConfig.BUNDLE_MODE &&
            (PlayerConfig.DEVELOPMENT || !PlayerConfig.URL.isEmpty());

    boolean recovering() { return recovering && store == null; }

    static UpdateManifest.Bank bundledAudio(Context context) {
        if (!PlayerConfig.HAS_AUDIO) return null;
        try (InputStream source = context.getAssets().open("base.beaudio")) {
            UpdateManifest.Bank bank = new UpdateManifest.Bank(0, read(source, UpdateManifest.MAX_AUDIO_BYTES));
            GameLogger.i("BlackEngine", "BE5 bundled cues=" + bank.ids.length + " bytes=" + bank.data.length);
            return bank;
        } catch (java.io.IOException | IllegalArgumentException e) {
            GameLogger.w("BlackEngine", "BE5 bundled audio unavailable", e);
            return null;
        }
    }

    static UpdateManifest.Texture bundledTexture(Context context) {
        // ASTC is only an embedded format. The signed update wire stays portable.
        try (InputStream source = context.getAssets().open("base.betex")) {
            return new UpdateManifest.Texture(0, read(source, UpdateManifest.MAX_TEXTURE_BYTES, true), true).compatible(PlayerConfig.SPRITES);
        } catch (java.io.IOException e) {
            throw new IllegalStateException("Cannot read bundled texture", e);
        }
    }

    private static File updateRoot(Context context) {
        File root = context.getNoBackupFilesDir();
        return PlayerConfig.GAME ? new File(root, "BEP1") : root;
    }

    void start(Context context) {
        if (PlayerConfig.GAME && !context.getPackageName().equals(PlayerConfig.APPLICATION_ID)) {
            throw new SecurityException("BEP1 requires the installed application ID");
        }
        if (!PlayerConfig.DEVELOPMENT && PlayerConfig.URL.isEmpty()) return;
        if (PlayerConfig.DEVELOPMENT && PlayerConfig.GAME) {
            GameLogger.i("BlackEngine", "BEP1 package=" + PlayerConfig.APPLICATION_ID + " cache=" + updateRoot(context));
        }
        pending = worker.scheduleWithFixedDelay(() -> {
            if (PlayerConfig.BUNDLE_MODE) {
                try {
                    if (store == null) {
                        store = new BundleStore(updateRoot(context).toPath(),
                                PlayerConfig.DEVELOPMENT ? "local-fixture" : PlayerConfig.URL, PlayerConfig.KEY, PlayerConfig.ASSET_GROUP, PlayerConfig.SPRITES, PlayerConfig.APPLICATION_ID,
                                PlayerConfig.PARTICLES,
                                message -> GameLogger.i("BlackEngine", "BE4 " + message));
                    }
                    recovering = false;
                    store.refresh((path, limit) -> download(context, path, limit));
                } catch (Exception e) {
                    recovering = false;
                    String detail = PlayerConfig.DEVELOPMENT && (e instanceof IllegalArgumentException || e instanceof SecurityException)
                            ? ": " + e.getMessage() : "";
                    GameLogger.w("BlackEngine", "BE4 rejected update: " + e.getClass().getSimpleName() + detail);
                    PlayerLog.warn(PlayerLog.Event.UPDATE_REJECTED,4);
                }
                return;
            }
            // Verify all cached assets before waiting for any network request.
            tint.restore(context);
            geometry.restore(context);
            detail.restore(context);
            cues.restore(context);
            tint.refresh(context);
            geometry.refresh(context);
            detail.refresh(context);
            cues.refresh(context);
        }, 0, PlayerConfig.DEVELOPMENT ? 2 : 60, TimeUnit.SECONDS);
    }

    static void pruneCommittedChunks(BundleStore owner) {
        worker.execute(() -> {
            try { owner.clean(); }
            catch (java.io.IOException e) { GameLogger.w("BlackEngine", "BE4 cache cleanup failed", e); }
        });
    }

    void stop() {
        if (pending != null) pending.cancel(false);
    }

    private static final class Feed {
        final String kind, name, extension;
        final int limit;
        int installed;
        AtomicFile cache;

        Feed(String kind, String name, String extension, int limit) {
            this.kind = kind;
            this.name = name;
            this.extension = extension;
            this.limit = limit;
        }

        void restore(Context context) {
            if (cache != null) return;
            cache = new AtomicFile(new File(updateRoot(context), kind + (PlayerConfig.SPRITES ? ".sprites.cache" : ".cache")));
            loadCache(true);
        }

        void refresh(Context context) {
            try {
                byte[] raw = download(context, name, 168);
                UpdateManifest next = new UpdateManifest(raw, PlayerConfig.KEY, kind, PlayerConfig.APPLICATION_ID);
                if (next.version <= installed) {
                    if (PlayerConfig.DEVELOPMENT && next.version < installed) {
                        GameLogger.w("BlackEngine", kind + " stale v" + next.version + "; keeping v" + installed);
                        PlayerLog.warn(PlayerLog.Event.UPDATE_REJECTED,kind.charAt(2)-'0');
                    }
                    return;
                }
                byte[] data = download(context, next.digest + extension, limit);
                if (this == tint) next.verifyColor(data);
                else if (this == detail) next.verifyTexture(data).compatible(PlayerConfig.SPRITES);
                else if (this == cues) next.verifyAudio(data);
                else next.verifyScene(data);
                FileOutputStream out = cache.startWrite();
                try {
                    out.write(raw.length);
                    out.write(raw);
                    out.write(data);
                    cache.finishWrite(out);
                } catch (Exception e) {
                    cache.failWrite(out);
                    throw e;
                }
                // AtomicFile may log and swallow a failed rename. Activate only after readback.
                loadCache(false);
            } catch (Exception e) {
                String detail = PlayerConfig.DEVELOPMENT && (e instanceof IllegalArgumentException || e instanceof SecurityException)
                        ? ": " + e.getMessage() : "";
                PlayerLog.warn(PlayerLog.Event.UPDATE_REJECTED,kind.charAt(2)-'0');
                GameLogger.w("BlackEngine", kind + " update unavailable; keeping v" + installed + ": " +
                        e.getClass().getSimpleName() + detail);
            }
        }

        private void loadCache(boolean restored) {
            try (DataInputStream stream = new DataInputStream(cache.openRead())) {
                byte[] raw = new byte[stream.readUnsignedByte()];
                stream.readFully(raw);
                UpdateManifest manifest = new UpdateManifest(raw, PlayerConfig.KEY, kind, PlayerConfig.APPLICATION_ID);
                if (manifest.version <= installed) return;
                byte[] data = read(stream, limit);
                if (this == tint) color = manifest.verifyColor(data);
                else if (this == detail) texture = manifest.verifyTexture(data).compatible(PlayerConfig.SPRITES);
                else if (this == cues) audio = manifest.verifyAudio(data);
                else scene = new Scene(manifest.version, manifest.verifyScene(data), restored);
                installed = manifest.version;
                if (restored) PlayerLog.info(PlayerLog.Event.CACHE_RESTORED,installed);
                if (this == tint) PlayerLog.info(PlayerLog.Event.TINT_ACTIVE,installed);
                GameLogger.i("BlackEngine", kind + " verified cache version=" + installed);
            } catch (FileNotFoundException firstLaunch) {
                // No update installed.
            } catch (Exception invalidCache) {
                GameLogger.w("BlackEngine", kind + " rejected invalid cache");
                PlayerLog.warn(PlayerLog.Event.UPDATE_REJECTED,kind.charAt(2)-'0');
            }
        }
    }

    private static byte[] download(Context context, String path, int limit) throws Exception {
        if (PlayerConfig.DEVELOPMENT) {
            // Compile-time constant. This branch is absent from regular APKs.
            File root = context.getExternalFilesDir(null);
            if (root == null) throw new FileNotFoundException("external files");
            try (InputStream stream = new FileInputStream(new File(root, "feed/" + path))) {
                return read(stream, limit);
            }
        }
        // The feed cannot select a host, port, protocol, or path. Do not let a
        // redirect broaden the packaged cleartext exception or downgrade TLS.
        if (!path.matches("(?:manifest|scene|texture|audio|bundle)\\.txt|[a-f0-9]{64}\\.(?:rgb|bemesh|betex|beaudio|becat|bechunk)"))
            throw new SecurityException("invalid update file");
        return downloadBounded(PlayerConfig.URL,path,limit,PlayerConfig.URL.startsWith("http://"));
    }

    static byte[] downloadBounded(String base, String path, int limit, boolean cleartext) throws Exception {
        URL endpoint = new URL(base + "/" + path);
        HttpURLConnection request = (HttpURLConnection)endpoint.openConnection();
        try {
            if (!("http".equals(endpoint.getProtocol()) && cleartext)
                    && !("https".equals(endpoint.getProtocol()) && request instanceof HttpsURLConnection))
                throw new SecurityException("invalid update transport");
            request.setConnectTimeout(5000);
            request.setReadTimeout(5000);
            request.setUseCaches(false);
            request.setInstanceFollowRedirects(false);
            if (request.getResponseCode() != 200) throw new java.io.IOException("HTTP status");
            try (InputStream stream = request.getInputStream()) { return read(stream, limit); }
        } finally {
            request.disconnect();
        }
    }

    private static byte[] read(InputStream stream, int limit) throws java.io.IOException {
        return read(stream,limit,false);
    }

    private static byte[] read(InputStream stream, int limit, boolean embedded) throws java.io.IOException {
        if (limit == UpdateManifest.MAX_TEXTURE_BYTES) {
            // Avoid ByteArrayOutputStream doubling to 32 MiB for a 2048x2048 upload.
            long start = System.nanoTime();
            byte[] header = new byte[12];
            DataInputStream in = new DataInputStream(stream);
            in.readFully(header);
            byte[] data = new byte[UpdateManifest.textureSize(header,embedded)];
            System.arraycopy(header, 0, data, 0, header.length);
            for (int pos = header.length; pos < data.length; ) {
                int n = stream.read(data, pos, data.length - pos);
                if (n < 0) throw new java.io.IOException("truncated texture");
                if (System.nanoTime() - start > TimeUnit.SECONDS.toNanos(30)) throw new java.io.IOException("deadline");
                pos += n;
            }
            if (stream.read() != -1) throw new java.io.IOException("trailing texture bytes");
            return data;
        }
        ByteArrayOutputStream data = new ByteArrayOutputStream(Math.min(limit, 32768));
        byte[] bytes = new byte[Math.min(limit + 1, 32768)];
        int n;
        long start = System.nanoTime();
        while ((n = stream.read(bytes)) >= 0) {
            if (System.nanoTime() - start > TimeUnit.SECONDS.toNanos(30)) throw new java.io.IOException("deadline");
            if (n > limit - data.size()) throw new java.io.IOException("oversize");
            data.write(bytes, 0, n);
        }
        return data.toByteArray();
    }
}
