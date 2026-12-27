package com.blackengine.player;

import java.io.FileOutputStream;
import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.nio.file.DirectoryStream;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.StandardCopyOption;
import java.security.SecureRandom;
import java.util.Arrays;
import java.util.HashMap;
import java.util.Map;
import java.util.HashSet;
import java.util.Set;
import java.util.regex.Pattern;
import java.util.function.Consumer;

/**
 * BE4 content store. One downloader thread prepares immutable candidates.
 * The RHI thread publishes only after both GPU allocations have succeeded.
 * active.bpk is a compact signed descriptor: index + LF + catalog. The
 * referenced chunks stay pinned; no second copy of the scene is required.
 */
final class BundleStore {
    static final int CHUNK = 262144;
    static final int BUDGET = 64 * 1024 * 1024;
    private static final int INDEX = 192, LEGACY = 8192, CATALOG = 262144;
    private static final Pattern ID = Pattern.compile("[a-z][a-z0-9_-]{0,31}");
    private static final Pattern HASH = Pattern.compile("[0-9a-f]{64}");

    interface Source { byte[] fetch(String path, int limit) throws Exception; }

    static final class Asset {
        final int bytes;
        final String[] hashes;

        Asset(String line, int channel) {
            String[] fields = line.split(":", 4);
            if (fields.length != 3 || !fields[0].equals("BE" + channel)
                    || !fields[1].matches("[1-9][0-9]{0,7}")) throw new IllegalArgumentException("asset");
            bytes = Integer.parseInt(fields[1]);
            if ((channel == 1 && bytes != 3)
                    || (channel == 2 && (bytes < 216 || bytes > UpdateManifest.MAX_MESH_BYTES || (bytes - 84) % 132 != 0))
                    || (channel == 3 && (bytes < 16 || bytes > UpdateManifest.MAX_TEXTURE_BYTES || bytes % 4 != 0))
                    || (channel == 5 && (bytes < 24 || bytes > UpdateManifest.MAX_AUDIO_BYTES || bytes % 4 != 0))) {
                throw new IllegalArgumentException("asset size");
            }
            hashes = fields[2].split(",", 66);
            if (hashes.length != (bytes + CHUNK - 1) / CHUNK) throw new IllegalArgumentException("chunk count");
            for (String hash : hashes) {
                if (!HASH.matcher(hash).matches()) throw new IllegalArgumentException("chunk hash");
            }
        }

        int size(int i) { return Math.min(CHUNK, bytes - i * CHUNK); }

        void registerSizes(Map<String,Integer> sizes) {
            for (int i = 0; i < hashes.length; ++i) {
                Integer old = sizes.put(hashes[i] + ".bechunk", size(i));
                if (old != null && old != size(i)) throw new IllegalArgumentException("inconsistent lengths");
            }
        }
    }

    static final class Catalog {
        final int rollout, speed;
        final int qualityTier, qualityMask;
        final String group;
        final Asset rgb, mesh, texture, audio;
        // Optional BPK4 payload in the exact BEParticlesCandidate ABI order.
        private final int[] particles;
        private final int[] qualityValues;
        private static final int[] MIN = {0,0,1,1,1,1,-1000000,-1000000,-1000000,0};
        private static final int[] MAX = {1,1,2147483646,4096,3600,3600,1000000,1000000,1000000,16777215};
        private static final String[] QUALITY_KEYS = {
            "render_scale_percent","shadow_map_size","shadow_cascades","virtual_shadow_map",
            "vsm_virtual_pages","vsm_physical_pages","gi_probes","gi_bounces",
            "lod_error_percent","visibility_percent","texture_mip_bias","particle_budget",
            "post_quality","target_fps"
        };
        private static final int[] QUALITY_LO = {50,256,1,0,0,0,0,0,25,25,0,0,0,30};
        private static final int[] QUALITY_HI = {200,16384,4,1,65536,16384,16384,4,400,400,4,1048576,3,120};
        private static final int[][] QUALITY_PRESETS = {
            {67,512,1,0,0,0,0,0,200,50,2,4096,0,30},
            {75,1024,2,0,0,0,64,1,150,75,1,16384,1,60},
            {100,2048,3,1,2048,512,256,2,100,100,0,65536,2,60},
            {100,4096,4,1,8192,2048,1024,3,75,150,0,262144,3,120}
        };

        int[] emitter() { return particles == null ? null : particles.clone(); }

        // [tier, mask, 14 canonical quality words] or null when no BPQ1 channel.
        int[] quality() {
            if (qualityValues == null) return null;
            int[] out = new int[16];
            out[0] = qualityTier;
            out[1] = qualityMask;
            System.arraycopy(qualityValues,0,out,2,14);
            return out;
        }

        private static int[] quality(String[] header) {
            if (header.length < 4 || header.length > 5 || !header[3].matches("[0-3]")) {
                throw new IllegalArgumentException("invalid BPQ1 header");
            }
            int tier = header[3].charAt(0) - '0';
            int[] words = QUALITY_PRESETS[tier].clone();
            int mask = 0;
            if (header.length == 5) {
                String field = header[4];
                if (field.length() > 512) throw new IllegalArgumentException("invalid BPQ1 overrides");
                String[] pairs = field.split(",", 9);
                if (pairs.length > 8) throw new IllegalArgumentException("too many BPQ1 overrides");
                boolean[] seen = new boolean[QUALITY_KEYS.length];
                for (String pair : pairs) {
                    String[] bits = pair.split("=", -1);
                    if (bits.length != 2) throw new IllegalArgumentException("invalid BPQ1 override");
                    int index = -1;
                    for (int i = 0; i < QUALITY_KEYS.length; ++i) {
                        if (QUALITY_KEYS[i].equals(bits[0])) { index = i; break; }
                    }
                    String token = bits[1];
                    if (index < 0 || seen[index] || token.length() > 10 || !token.matches("0|[1-9][0-9]*")) {
                        throw new IllegalArgumentException("invalid BPQ1 override");
                    }
                    int value = Integer.parseInt(token);
                    if (value < QUALITY_LO[index] || value > QUALITY_HI[index]
                            || (index == 13 && value != 30 && value != 60 && value != 120)) {
                        throw new IllegalArgumentException("invalid BPQ1 override range");
                    }
                    seen[index] = true;
                    mask |= 1 << index;
                    words[index] = value;
                }
            }
            if (words[3] == 1 && (words[4] < 1 || words[5] < 1)) {
                throw new IllegalArgumentException("invalid BPQ1 VSM combination");
            }
            return new int[] {tier, mask, words[0], words[1], words[2], words[3], words[4], words[5],
                words[6], words[7], words[8], words[9], words[10], words[11], words[12], words[13]};
        }

        private static int[] emitter(String[] header, boolean sprites, boolean supported) {
            int[] values = new int[10];
            for (int i = 0; i < values.length; ++i) {
                String token = header[4 + i];
                if (token.length() > 10) throw new IllegalArgumentException("particle integer");
                int value = Integer.parseInt(token);
                if (value < MIN[i] || value > MAX[i] || !Integer.toString(value).equals(token)) {
                    throw new IllegalArgumentException("particle integer");
                }
                values[i] = value;
            }
            if (sprites && values[1] != 1) throw new IllegalArgumentException("sprite particle space");
            if (!supported && values[0] != 0) throw new IllegalArgumentException("particle module unavailable");
            return values;
        }

        Catalog(byte[] bytes) { this(bytes, ""); }

        Catalog(byte[] bytes, String selector) { this(bytes, selector, false); }

        Catalog(byte[] bytes, String selector, boolean project) {
            this(bytes, selector, project, false, false);
        }

        Catalog(byte[] bytes, String selector, boolean project, boolean sprites, boolean particleModule) {
            if (bytes.length > CATALOG) throw new IllegalArgumentException("catalog length");
            for (byte b : bytes) {
                if (b != 10 && (b < 33 || b > 126)) throw new IllegalArgumentException("catalog ASCII");
            }
            // Positive split limits preserve a final empty field and bound allocations on bad input.
            String[] lines = new String(bytes, StandardCharsets.US_ASCII).split("\n", 514);
            if (lines.length > 513) throw new IllegalArgumentException("node limit");
            String[] header = lines[0].split(":", 15);
            if (header.length < 2 || !header[1].matches("0|[1-9][0-9]{0,4}")) {
                throw new IllegalArgumentException("catalog");
            }
            rollout = Integer.parseInt(header[1]);
            if (rollout > 10000) throw new IllegalArgumentException("rollout");
            boolean tuned = false;
            if (header[0].equals("BPQ1")) {
                if (!project) throw new IllegalArgumentException("invalid BPQ1 scope");
                int[] resolved = quality(header);
                qualityTier = resolved[0];
                qualityMask = resolved[1];
                qualityValues = Arrays.copyOfRange(resolved, 2, 16);
                speed = 0;
                particles = null;
                header = new String[] {"BPK2", header[1], header[2]};
            } else {
                qualityTier = -1;
                qualityMask = 0;
                qualityValues = null;
                boolean emitter = header[0].equals("BPK4");
                tuned = emitter || header[0].equals("BPK3");
                if (tuned && (!project || header.length != (emitter ? 14 : 4) || !header[3].matches("[1-4]"))) {
                    throw new IllegalArgumentException("invalid gameplay speed or scope");
                }
                speed = tuned ? header[3].charAt(0) - '0' : 0;
                particles = emitter ? emitter(header, sprites, particleModule) : null;
            }
            if (header[0].equals("BPK1")) {
                if (bytes.length > LEGACY || header.length != 2 || !selector.isEmpty()
                        || (lines.length != 4 && lines.length != 5)) throw new IllegalArgumentException("legacy catalog");
                group = "";
                rgb = new Asset(lines[1], 1);
                mesh = new Asset(lines[2], 2);
                texture = new Asset(lines[3], 3);
                audio = lines.length == 5 ? new Asset(lines[4], 5) : null;
                return;
            }
            if ((!tuned && (!header[0].equals("BPK2") || header.length != 3)) || !ID.matcher(header[2]).matches()) {
                throw new IllegalArgumentException("graph header");
            }
            String fallback = header[2];
            group = selector.isEmpty() ? fallback : selector;
            Map<String,Asset[]> nodes = new HashMap<>();
            Set<String> packages = new HashSet<>();
            Map<String,Integer> chunkLengths = new HashMap<>();
            for (int i = 1; i < lines.length; ++i) {
                String[] row = lines[i].split(":", 3);
                if (row.length != 3 || !ID.matcher(row[1]).matches() || nodes.containsKey(row[1])) {
                    throw new IllegalArgumentException("graph node");
                }
                // Each asset ID gets its own object, even when its bytes match another ID.
                // Keep only four resolved references per node; no recursive expansion of diamonds.
                Asset[] closure = new Asset[6];
                if (row[0].equals("A")) {
                    if (!row[2].startsWith("BE") || row[2].length() < 4) throw new IllegalArgumentException("asset kind");
                    int channel = row[2].charAt(2) - '0';
                    if (channel != 1 && channel != 2 && channel != 3 && channel != 5) {
                        throw new IllegalArgumentException("asset kind");
                    }
                    closure[channel] = new Asset(row[2], channel);
                    closure[channel].registerSizes(chunkLengths);
                } else if (row[0].equals("P")) {
                    String[] refs = row[2].split(",", 33);
                    if (refs.length > 32) throw new IllegalArgumentException("reference limit");
                    Set<String> distinct = new HashSet<>();
                    for (String ref : refs) {
                        Asset[] prior = nodes.get(ref);
                        if (prior == null || !distinct.add(ref)) throw new IllegalArgumentException("graph reference");
                        for (int kind = 1; kind < prior.length; ++kind) {
                            if (prior[kind] == null) continue;
                            if (closure[kind] != null && closure[kind] != prior[kind]) {
                                throw new IllegalArgumentException("ambiguous package");
                            }
                            closure[kind] = prior[kind];
                        }
                    }
                    packages.add(row[1]);
                } else throw new IllegalArgumentException("graph row");
                nodes.put(row[1], closure);
            }
            requireComplete(nodes, packages, fallback);
            Asset[] chosen = requireComplete(nodes, packages, group);
            rgb = chosen[1];
            mesh = chosen[2];
            texture = chosen[3];
            audio = chosen[5];
        }

        private static Asset[] requireComplete(Map<String,Asset[]> nodes, Set<String> packages, String id) {
            Asset[] resolved = nodes.get(id);
            if (!packages.contains(id) || resolved[1] == null || resolved[2] == null || resolved[3] == null) {
                throw new IllegalArgumentException("missing or incomplete package");
            }
            return resolved;
        }

        void pin(Map<String,Integer> sizes) {
            for (Asset asset : new Asset[]{rgb, mesh, texture, audio}) {
                if (asset != null) asset.registerSizes(sizes);
            }
        }
    }

    static final class Release {
        final UpdateManifest index;
        final Catalog catalog;
        final int color;
        final float[] mesh;
        final UpdateManifest.Texture texture;
        final UpdateManifest.Bank audio;
        Release(UpdateManifest index, Catalog catalog, byte[] rgb, byte[] mesh, byte[] image, byte[] sound) {
            this.index = index;
            this.catalog = catalog;
            this.color = (rgb[0] & 255) << 16 | (rgb[1] & 255) << 8 | (rgb[2] & 255);

            this.texture = new UpdateManifest.Texture(index.version, image);
            this.mesh = UpdateManifest.decodeScene(mesh, texture.layers);
            this.audio = sound == null ? null : new UpdateManifest.Bank(index.version, sound);
        }
    }

    private final Path dir;
    private final String key, selector, applicationId;
    private final boolean sprites, particleModule;
    private final Consumer<String> log;
    private final int bucket;
    private UpdateManifest floor;
    private Catalog pinned;
    private volatile Release active, pending;
    private int reused, fetched;

    BundleStore(Path parent, String url, String key, Consumer<String> log) throws Exception {
        this(parent, url, key, "", log);
    }

    BundleStore(Path parent, String url, String key, String selector, Consumer<String> log) throws Exception {
        this(parent, url, key, selector, false, log);
    }

    BundleStore(Path parent, String url, String key, String selector, boolean sprites, Consumer<String> log) throws Exception {
        this(parent, url, key, selector, sprites, "", log);
    }

    BundleStore(Path parent, String url, String key, String selector, boolean sprites, String applicationId,
                Consumer<String> log) throws Exception {
        this(parent,url,key,selector,sprites,applicationId,false,log);
    }

    BundleStore(Path parent, String url, String key, String selector, boolean sprites, String applicationId,
                boolean particleModule, Consumer<String> log) throws Exception {
        this.particleModule = particleModule;
        this.applicationId = applicationId;
        this.sprites = sprites;
        if (!selector.isEmpty() && !ID.matcher(selector).matches()) throw new IllegalArgumentException("asset group");
        this.selector = selector;
        this.key = key;
        this.log = log;
        // Keep pre-graph cache keys stable when following the signed default.
        String scope = url + "\n" + key + (selector.isEmpty() ? "" : "\n" + selector);
        if (!applicationId.isEmpty()) scope += "\nBEP1:" + applicationId;
        if (sprites) scope += "\nsprites-v1\n";
        String id = UpdateManifest.sha256(scope.getBytes(StandardCharsets.UTF_8));
        dir = Files.createDirectories(parent.resolve("be4-" + id));
        Files.deleteIfExists(dir.resolve("partial"));
        Files.deleteIfExists(dir.resolve("candidate"));
        Path record = dir.resolve("active.bpk");
        if (Files.exists(record)) {
            try {
                byte[] saved = bounded(record, INDEX + 1 + CATALOG);
                int split = 0;
                while (split < saved.length && saved[split] != 10) ++split;
                if (split > INDEX || split == saved.length) throw new IOException("descriptor length");
                floor = new UpdateManifest(Arrays.copyOf(saved, split), key, "BE4", applicationId);
                byte[] catalog = Arrays.copyOfRange(saved, split + 1, saved.length);
                floor.verifyDigest(catalog);
                pinned = new Catalog(catalog, selector, !applicationId.isEmpty(), sprites, particleModule);
                active = assemble(floor, pinned, null);
                log.accept("restored v" + floor.version);
            } catch (Exception e) {
                // Retain a valid signed version floor even when a chunk needs redownloading.
                log.accept("invalid local generation: " + e.getClass().getSimpleName());
            }
        }
        Path slot = dir.resolve("bucket");
        if (!Files.exists(slot)) {
            write(slot, Integer.toString(new SecureRandom().nextInt(10000)).getBytes(StandardCharsets.US_ASCII));
        }
        String number = new String(bounded(slot, 4), StandardCharsets.US_ASCII);
        if (!number.matches("0|[1-9][0-9]{0,3}")) throw new IOException("invalid rollout bucket");
        bucket = Integer.parseInt(number);
    }

    private static byte[] bounded(Path path, int limit) throws IOException {
        if (Files.size(path) > limit) throw new IOException("oversize record");
        return Files.readAllBytes(path);
    }

    private static void replace(Path from, Path to) throws IOException {
        Files.move(from, to, StandardCopyOption.ATOMIC_MOVE, StandardCopyOption.REPLACE_EXISTING);
    }

    private void write(Path path, byte[] data) throws IOException {
        Path tmp = dir.resolve("partial");
        try {
            try (FileOutputStream out = new FileOutputStream(tmp.toFile())) {
                out.write(data);
                out.getFD().sync();
            }
            replace(tmp, path);
        } finally { Files.deleteIfExists(tmp); }
    }

    private byte[] read(Asset asset, Source source) throws Exception {
        byte[] bytes = new byte[asset.bytes];
        for (int i = 0; i < asset.hashes.length; ++i) {
            String hash = asset.hashes[i];
            String name = hash + ".bechunk";
            Path path = dir.resolve(name);
            int n = asset.size(i);
            byte[] chunk = null;
            if (Files.exists(path) && Files.size(path) == n) {
                byte[] local = bounded(path, n);
                if (hash.equals(UpdateManifest.sha256(local))) chunk = local;
            }
            if (chunk != null) ++reused;
            else {
                if (source == null) throw new IOException("missing or corrupt chunk");
                byte[] incoming = source.fetch(name, n);
                if (incoming.length != n || !hash.equals(UpdateManifest.sha256(incoming))) {
                    throw new SecurityException("chunk integrity");
                }
                write(path, incoming);
                ++fetched;
                chunk = incoming;
            }
            System.arraycopy(chunk, 0, bytes, i * CHUNK, n);
        }
        return bytes;
    }

    private Release assemble(UpdateManifest index, Catalog catalog, Source source) throws Exception {
        byte[] rgb = read(catalog.rgb, source);
        byte[] mesh = read(catalog.mesh, source);
        Release next = new Release(index, catalog, rgb, mesh, read(catalog.texture, source),
                catalog.audio == null ? null : read(catalog.audio, source));
        next.texture.compatible(sprites);
        return next;
    }

    private void collect(Catalog candidate) throws IOException {
        Map<String,Integer> keep = new HashMap<>();
        if (pinned != null) pinned.pin(keep);
        if (candidate != null) candidate.pin(keep);
        // Reserve every unique future chunk and one atomic write before downloading.
        long reserved = CHUNK;
        for (int bytes : keep.values()) reserved += bytes;
        if (reserved > BUDGET) throw new IOException("chunk budget");
        try (DirectoryStream<Path> entries = Files.newDirectoryStream(dir, "*.bechunk")) {
            for (Path path : entries) {
                Integer size = keep.get(path.getFileName().toString());
                if (size == null || Files.size(path) != size) Files.delete(path);
            }
        }
    }

    void refresh(Source source) throws Exception {
        if (pending != null) return;
        reused = fetched = 0;
        byte[] raw = source.fetch("bundle.txt", INDEX);
        if (raw.length > INDEX) throw new IllegalArgumentException("index length");
        UpdateManifest next = new UpdateManifest(raw, key, "BE4", applicationId);
        if (floor != null) {
            if (next.version < floor.version || (next.version == floor.version && !next.digest.equals(floor.digest))) {
                throw new SecurityException("stale or conflicting root");
            }
            if (next.version == floor.version && active != null) return;
        }
        byte[] catalog = source.fetch(next.digest + ".becat", CATALOG);
        next.verifyDigest(catalog);
        Catalog parsed = new Catalog(catalog, selector, !applicationId.isEmpty(), sprites, particleModule);
        if (bucket >= parsed.rollout && (floor == null || next.version != floor.version)) {
            log.accept("ineligible v" + next.version);
            return;
        }
        collect(parsed);
        Release release;
        try {
            release = assemble(next, parsed, source);
        } finally {
            log.accept("transfer v" + next.version + " reused=" + reused + " fetched=" + fetched +
                    (parsed.group.isEmpty() ? "" : " group=" + parsed.group));
        }
        byte[] descriptor = Arrays.copyOf(raw, raw.length + 1 + catalog.length);
        descriptor[raw.length] = 10;
        System.arraycopy(catalog, 0, descriptor, raw.length + 1, catalog.length);
        write(dir.resolve("candidate"), descriptor);
        pending = release;
    }

    // Only the renderer calls these methods. No network or payload I/O under the renderer lock.
    Release next() {
        Release candidate = pending;
        return candidate != null ? candidate : active;
    }

    synchronized boolean commit(Release release) throws IOException {
        if (release == active) return false;
        if (release != pending) throw new IOException("generation superseded");
        replace(dir.resolve("candidate"), dir.resolve("active.bpk"));
        floor = release.index;
        pinned = release.catalog;
        active = release;
        pending = null;
        return true;
    }

    synchronized void reject(Release release) {
        if (pending == release) pending = null;
    }

    // Called on the downloader thread, never while preparing a new candidate.
    void clean() throws IOException {
        if (pending == null) collect(null);
    }
}
