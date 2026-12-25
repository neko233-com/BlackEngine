package com.blackengine.player;

import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.Base64;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import static java.nio.charset.StandardCharsets.US_ASCII;

/** Exercises the exact selector, downloader and offline descriptor used by the APK. */
public final class GraphTest {
    private static int negative;
    private static Path fixture, parent;
    private static String key;
    private interface Action { void run() throws Exception; }

    private static void require(boolean ok, String why) {
        if (!ok) throw new AssertionError(why);
    }

    private static void reject(Action action) throws Exception {
        try { action.run(); }
        catch (IllegalArgumentException | SecurityException | IOException expected) {
            ++negative;
            return;
        }
        throw new AssertionError("bad graph accepted");
    }

    private static BundleStore.Catalog parse(String graph, String group) {
        return new BundleStore.Catalog(graph.getBytes(US_ASCII), group);
    }

    private static void particles(String graph) throws Exception {
        String rows = graph.substring(graph.indexOf('\n'));
        String prefix = "BPK4:10000:main:3:";
        String[] low = "0:0:1:1:1:1:-1000000:-1000000:-1000000:0".split(":");
        String[] high = "1:1:2147483646:4096:3600:3600:1000000:1000000:1000000:16777215".split(":");
        String values = String.join(":",high);
        byte[] enabled = (prefix+values+rows).getBytes(US_ASCII);
        byte[] disabled = (prefix+String.join(":",low)+rows).getBytes(US_ASCII);
        BundleStore.Catalog result = new BundleStore.Catalog(enabled,"night",true,true,true);
        require(result.speed == 3 && result.group.equals("night"), "BPK4 selection");
        require(Arrays.equals(result.emitter(),Arrays.stream(high).mapToInt(Integer::parseInt).toArray()), "BPK4 ABI order");
        result.emitter()[2] = 0;
        require(result.emitter()[2] == 2147483646, "candidate is immutable");
        require(new BundleStore.Catalog(disabled,"",true,false,false).emitter()[0] == 0, "no module, signed off");
        reject(() -> new BundleStore.Catalog(enabled,"",false,true,true));
        reject(() -> new BundleStore.Catalog(enabled,"",true,true,false));
        reject(() -> new BundleStore.Catalog(disabled,"",true,true,true));
        for (int i=0;i<high.length;++i) {
            for (String bad : new String[]{"", "-0", "00", "+1", "01", "1.0", "1e0", "-01", "2147483648",
                    Integer.toString(Integer.parseInt(low[i])-1),Integer.toString(Integer.parseInt(high[i])+1)}) {
                String[] fields = high.clone();
                fields[i] = bad;
                byte[] bytes = (prefix+String.join(":",fields)+rows).getBytes(US_ASCII);
                reject(() -> new BundleStore.Catalog(bytes,"",true,false,true));
            }
        }
        for (String bad : new String[]{prefix+values+":",prefix+values+":0",prefix+values.substring(2),
                prefix.replace(":3:",":04:")+values, prefix.replace("BPK4","BPK3")+values,
                prefix.replace(":3:",":0:")+values, prefix.replace("10000","10001")+values}) {
            reject(() -> new BundleStore.Catalog((bad+rows).getBytes(US_ASCII),"",true,false,true));
        }
    }

    private static void boundaries() throws Exception {
        String red = "a".repeat(64), mesh = "b".repeat(64), tile = "c".repeat(64);
        String base = "BPK2:10000:main\nA:r:BE1:3:" + red + "\nA:m:BE2:216:" + mesh + "\nP:pair:m,r"
                + "\nA:t:BE3:16:" + tile + "\nP:main:pair,t";
        require(parse(base, "").group.equals("main"), "signed default");
        require(new BundleStore.Catalog(base.getBytes(US_ASCII), "", true).speed == 0, "BPK2 default speed");
        String graph = base.replace("BPK2","BPK3") + "\nP:night:main";
        particles(graph);
        require(parse(base,"").emitter() == null,"legacy defaults");
        reject(() -> new BundleStore.Catalog(graph.getBytes(US_ASCII), "", true));
        for (String badSpeed : new String[]{"", "0", "-1", "5", "01", "22", " 1", "+2", "3.0", "2:", ":1"}) {
            byte[] bytes = graph.replaceFirst("main", "main:" + badSpeed).getBytes(US_ASCII);
            reject(() -> new BundleStore.Catalog(bytes, "", true));
        }
        for (int speed = 1; speed <= 4; ++speed) {
            byte[] bytes = graph.replaceFirst("main", "main:" + speed).getBytes(US_ASCII);
            reject(() -> new BundleStore.Catalog(bytes, ""));
            BundleStore.Catalog tuned = new BundleStore.Catalog(bytes, "night", true);
            require(tuned.speed == speed && tuned.group.equals("night") && tuned.emitter() == null, "BPK3 speed and override");
            require(new BundleStore.Catalog(bytes, "", true).group.equals("main"), "BPK3 default group");
        }
        for (String bad : new String[]{
                base + "\n", base + "\n\nP:extra:t", base.replace("\n", "\r\n"), base + "\u0000",
                base.replace("BPK2","BPK3"), base.replace("10000","10001"), base.replace("10000","00"),
                base.replace("10000","-1"), base.replace("10000"," 5"), base.replace(":main\n",":main:extra\n"),
                base.replace(":main\n",":absent\n"), base.replace(":main\n",":pair\n"), base.replace(":main\n",":r\n"),
                base.replace(":main\n",":pair\n") + "\nP:complete:main",
                base.replace(":BE2:",":BE4:"), base.replace(":BE2:",":BE02:"), base.replace(":BE2:",":BE5:"),
                base + "\nA:r:BE1:3:" + red, base + "\nP:r:t", base + "\nA:pair:BE1:3:" + red,
                base + "\nA:h:BE1:03:" + red, base + "\nA:h:BE1:4:" + red, base + "\nA:h:BE1:3:" + tile,
                base + "\nA:h:BE1:3:" + red.toUpperCase(), base + "\nA:h:BE1:3:" + red + ",",
                base + "\nA:h:BE1:3:" + red + ":extra", base + "\nA:h:BE5:24:" + red + "," + mesh,
                base + "\nP:duplicate:pair,main,main", base + "\nP:self:self", base + "\nP:forward:q\nP:q:t",
                base + "\nP:no:unknown", base + "\nP:empty:", base + "\nP:missing:r,", base + "\nP:no:r:t",
                base + "\nP:bad:pair,main,wrong", base + "\nQ:bad:t", base + "\nP:bad:t\nP:bad:r",
                base + "\nA:copy:BE1:3:" + red + "\nP:unused:main,copy",
                base + "\nA:copy:BE1:3:" + red + "\nP:second:copy,m\nP:unused:pair,second"}) {
            reject(() -> parse(bad, ""));
        }
        for (String id : new String[]{"1", "-id", "_", "UPPER", "a".repeat(33), "a/b", "q.", "a b", "a\n"}) {
            reject(() -> parse(base + "\nP:" + id + ":r", ""));
            reject(() -> parse(base, id));
        }
        for (String id : new String[]{"r", "pair", "unknown"}) reject(() -> parse(base, id));
        reject(() -> parse(base.replace(":main\n",":pair\n"), "main"));
        byte[] nonAscii = base.getBytes(US_ASCII);
        nonAscii[0] = (byte)0xff;
        reject(() -> new BundleStore.Catalog(nonAscii));
        String id32 = "a-" + "_".repeat(30);
        require(parse(base + "\nP:" + id32 + ":main", id32).group.equals(id32), "32-char ID");
        StringBuilder rows = new StringBuilder(base);
        for (int i = 0; i < 507; i++) rows.append("\nP:q").append(i).append(":main")
                .append(i == 0 ? "" : ",q" + (i - 1));
        parse(rows.toString(), "q506");
        reject(() -> parse(rows + "\nP:x:r", ""));
        StringBuilder refs = new StringBuilder(base);
        List<String> many = new ArrayList<>();
        for (int i = 0; i < 32; i++) {
            refs.append("\nP:d").append(i).append(":main");
            many.add("d" + i);
        }
        refs.append("\nP:diamond:").append(String.join(",", many));
        parse(refs.toString(), "diamond");
        reject(() -> parse(refs + ",r", ""));
        // Exercise the exact 256 KiB ceiling with valid 65-chunk textures in unrelated rows.
        StringBuilder large = new StringBuilder(base);
        String suffix = ":BE3:16777228:" + ("d".repeat(64) + ",").repeat(64) + "e".repeat(64);
        int limit = 262144;
        for (int i = 0; large.length() + suffix.length() + 48 < limit; i++) {
            large.append("\nA:z").append(i).append(suffix);
        }
        for (int i = 0; limit - large.length() > 40; i++) large.append("\nP:p").append(100 + i).append(":main");
        large.append("\nP:").append("x".repeat(limit - large.length() - 5)).append(":main");
        require(large.length() == limit, "catalog test geometry");
        parse(large.toString(), "");
        reject(() -> parse(large.toString().replace("P:xxx", "P:xxxx"), ""));
    }

    private static final class Origin implements BundleStore.Source {
        final Path metadata;
        final List<String> chunks = new ArrayList<>();
        boolean breakFirst;
        Origin(String root) { metadata = fixture.resolve(root); }
        public byte[] fetch(String name, int limit) throws Exception {
            Path file = metadata.resolve(name);
            if (name.endsWith(".bechunk")) {
                chunks.add(name);
                if (!metadata.endsWith("editor")) file = fixture.resolve("chunks").resolve(name);
            }
            byte[] data = Files.readAllBytes(file);
            require(data.length <= limit, "transport bound");
            if (breakFirst && name.endsWith(".bechunk")) data[0] ^= 1;
            return data;
        }
    }

    private static BundleStore open(String group) throws Exception {
        return new BundleStore(parent, "unit", key, group, unused -> {});
    }

    private static List<String> order(BundleStore.Release release) {
        List<String> chunks = new ArrayList<>();
        BundleStore.Catalog c = release.catalog;
        for (BundleStore.Asset asset : new BundleStore.Asset[]{c.rgb,c.mesh,c.texture,c.audio}) {
            if (asset != null) for (String hash : asset.hashes) chunks.add(hash + ".bechunk");
        }
        return chunks;
    }

    private static void quality() throws Exception {
        String red = "a".repeat(64), mesh = "b".repeat(64), tile = "c".repeat(64);
        String rows = "\nA:r:BE1:3:" + red + "\nA:m:BE2:216:" + mesh
                + "\nA:t:BE3:16:" + tile + "\nP:main:m,r,t";
        String prefix = "BPQ1:10000:main:2:";
        String sample = prefix + "gi_probes=128,render_scale_percent=80" + rows;
        BundleStore.Catalog ok = new BundleStore.Catalog(sample.getBytes(US_ASCII), "", true);
        int[] q = ok.quality();
        require(q != null && q[0] == 2 && q[1] == 65 && q[2] == 80 && q[2 + 6] == 128
                && q[2 + 13] == 60 && ok.speed == 0 && ok.emitter() == null, "BPQ1 quality words");
        require(new BundleStore.Catalog("BPQ1:10000:main:3" .concat(rows).getBytes(US_ASCII), "", true)
                .quality()[2 + 11] == 262144, "BPQ1 ultra preset");
        reject(() -> new BundleStore.Catalog(sample.getBytes(US_ASCII), "", false));
        for (String bad : new String[]{
                "BPQ1:10000:main:9" + rows,
                "BPQ1:10000:main:2:gi_probes=99999" + rows,
                "BPQ1:10000:main:2:target_fps=45" + rows,
                "BPQ1:10000:main:2:virtual_shadow_map=2" + rows,
                "BPQ1:10000:main:2:gi_probes=1,gi_probes=2" + rows,
                prefix + "extra=1" + rows }) {
            reject(() -> new BundleStore.Catalog(bad.getBytes(US_ASCII), "", true));
        }
    }

    public static void main(String[] args) throws Exception {
        quality();
        fixture = Path.of(args[0]);
        parent = Files.createDirectory(fixture.resolve("cache"));
        key = Base64.getEncoder().encodeToString(Files.readAllBytes(fixture.resolve("public.der")));
        boundaries();
        reject(() -> open("Bad"));
        BundleStore quiet = open("quiet");
        Origin v1 = new Origin("v1");
        quiet.refresh(v1);
        require(quiet.next().audio == null && v1.chunks.size() == 3 && v1.chunks.equals(order(quiet.next())), "quiet closure");
        quiet.commit(quiet.next());
        Map<String,Integer> keep = new HashMap<>();
        quiet.next().catalog.pin(keep);
        require(keep.keySet().equals(new java.util.HashSet<>(v1.chunks)), "pinned unrelated chunks");
        Path dir;
        try (var entries = Files.list(parent)) { dir = entries.findFirst().orElseThrow(); }
        Path record = dir.resolve("active.bpk");
        byte[] before = Files.readAllBytes(record);
        require(before.length > 8192 && open("quiet").next().audio == null, "large offline descriptor");
        require(open("").next() == null && open("main").next() == null, "selector scope");
        for (String name : new String[]{"malformed","missing","legacy"}) {
            Origin bad = new Origin(name);
            reject(() -> quiet.refresh(bad));
            require(bad.chunks.isEmpty(), "fetched before validating all nodes");
        }
        Origin corrupt = new Origin("v2");
        corrupt.breakFirst = true;
        reject(() -> quiet.refresh(corrupt));
        require(Arrays.equals(before, Files.readAllBytes(record)) && quiet.next().index.version == 1, "lost active generation");
        Origin v2 = new Origin("v2");
        quiet.refresh(v2);
        require(v2.chunks.size() == 1 && quiet.next().color == 0x3B91FF, "closure reuse");
        quiet.commit(quiet.next());
        quiet.clean();
        try (var entries = Files.list(dir)) {
            require(entries.filter(p -> p.toString().endsWith(".bechunk")).count() == 3, "GC leaked old/unselected chunks");
        }
        reject(() -> quiet.refresh(new Origin("conflict")));
        reject(() -> quiet.refresh(new Origin("v1")));
        Origin held = new Origin("held");
        quiet.refresh(held);
        require(held.chunks.isEmpty() && quiet.next().index.version == 2, "rollout");
        // Same signed version can repair one corrupted local chunk, but cannot change its selection.
        Files.write(dir.resolve(v2.chunks.get(0)), new byte[3]);
        BundleStore repair = open("quiet");
        require(repair.next() == null, "corrupt offline chunk");
        reject(() -> repair.refresh(new Origin("conflict")));
        Origin retry = new Origin("v2");
        repair.refresh(retry);
        repair.commit(repair.next());
        require(retry.chunks.equals(v2.chunks) && open("quiet").next().color == 0x3B91FF, "same-hash repair");
        BundleStore follow = open("");
        Origin first = new Origin("v1");
        follow.refresh(first);
        require(follow.next().catalog.group.equals("main") && first.chunks.equals(order(follow.next()))
                && first.chunks.size() == 4 && follow.next().audio != null, "default sound");
        follow.commit(follow.next());
        follow.refresh(new Origin("v2"));
        require(follow.next().catalog.group.equals("night") && follow.next().audio != null, "new signed default");
        follow.commit(follow.next());
        require(open("").next().catalog.group.equals("night") && open("quiet").next().audio == null, "isolated recovery");
        // Cross-check the independent fixtures against the actual authoring pipeline.
        for (String profile : new String[]{"", "quiet", "night"}) {
            BundleStore editor = new BundleStore(parent, "editor", key, profile, unused -> {});
            Origin exported = new Origin("editor");
            editor.refresh(exported);
            BundleStore.Release r = editor.next();
            require(r.catalog.group.equals(profile.isEmpty() ? "main" : profile)
                    && r.color == (profile.equals("night") ? 0x3B91FF : 0xF45B40)
                    && (r.audio == null) == profile.equals("quiet") && order(r).equals(exported.chunks),
                    "published editor graph " + profile);
        }
        System.out.println("Android BPK2/BPK3/BPK4 speed, particles and selection, 256 KiB catalog, isolation, repair, default change and "
                + negative + " negative cases passed");
    }
}
