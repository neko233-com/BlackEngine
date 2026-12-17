package com.blackengine.player;

import java.io.IOException;
import java.nio.ByteBuffer;
import java.nio.ByteOrder;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.Arrays;
import java.util.Base64;

public final class LayerTest {
    private static int negative;
    private static Path dir;
    private static String key;
    private interface Action { void run() throws Exception; }
    private static void require(boolean pass, String why) {
        if (!pass) throw new AssertionError(why);
    }
    private static void reject(Action action) throws Exception {
        try { action.run(); }
        catch (IllegalArgumentException | SecurityException | IOException expected) {
            ++negative;
            return;
        }
        throw new AssertionError("invalid material accepted");
    }

    private static byte[] header(int w, int h, int depth) {
        return ByteBuffer.allocate(12).order(ByteOrder.LITTLE_ENDIAN).putInt(0x32585442)
                .putShort((short)w).putShort((short)h).putInt(depth).array();
    }

    private static void textures() throws Exception {
        require(UpdateManifest.textureSize(header(2048,1024,2)) == UpdateManifest.MAX_TEXTURE_BYTES, "texel cap");
        require(UpdateManifest.textureSize(header(256,256,64)) == UpdateManifest.MAX_TEXTURE_BYTES, "layer cap");
        require(UpdateManifest.textureSize(header(1,1,2)) == 20, "minimum BTX2");
        for (int d : new int[]{-1,0,1,65,65537,Integer.MIN_VALUE,Integer.MAX_VALUE}) {
            reject(() -> UpdateManifest.textureSize(header(1,1,d)));
        }
        for (int dim : new int[]{0,2049,65535}) {
            reject(() -> UpdateManifest.textureSize(header(dim,1,2)));
            reject(() -> UpdateManifest.textureSize(header(1,dim,2)));
        }
        reject(() -> UpdateManifest.textureSize(header(2048,1025,2)));
        reject(() -> UpdateManifest.textureSize(header(65535,65535,64)));
        reject(() -> UpdateManifest.textureSize(header(257,256,64)));
        // Sprite projects accept exactly one 512x512 BTX1 atlas. A 3D texture may have equal byte size.
        for (int w : new int[]{128,256,512,1024,2048}) {
            byte[] atlas = ByteBuffer.allocate(12+4*512*512).order(ByteOrder.LITTLE_ENDIAN)
                    .putInt(0x31585442).putInt(w).putInt(512*512/w).array();
            UpdateManifest.Texture image = new UpdateManifest.Texture(1,atlas);
            require(image.compatible(false)==image,"3D texture");
            if (w==512) require(image.compatible(true)==image,"atlas");
            else reject(() -> image.compatible(true));
        }
        for (int w : new int[]{256,512}) {
            byte[] array = Arrays.copyOf(header(w,512,2),12+4*w*512*2);
            UpdateManifest.Texture image = new UpdateManifest.Texture(1,array);
            reject(() -> image.compatible(true));
        }
        byte[] warm = Files.readAllBytes(dir.resolve("warm.betex"));
        byte[] cool = Files.readAllBytes(dir.resolve("cool.betex"));
        UpdateManifest.Texture texture = new UpdateManifest.Texture(1,warm);
        require(texture.layers == 2 && texture.width == 8 && texture.height == 8, "published BTX2");
        require(Arrays.equals(warm,0,268,cool,0,268) && !Arrays.equals(warm,cool), "second-layer-only fixture");
        require(new UpdateManifest.Texture(1, Files.readAllBytes(dir.resolve("one.betex"))).layers == 1, "BTX1");
        for (int delta : new int[]{-256,-4,-1,1,4}) {
            reject(() -> new UpdateManifest.Texture(1,Arrays.copyOf(warm,warm.length+delta)));
        }
        warm[3] = '3';
        reject(() -> new UpdateManifest.Texture(1,warm));
    }

    private static void scenes() throws Exception {
        byte[] bytes = Files.readAllBytes(dir.resolve("scene.bemesh"));
        float[] scene = UpdateManifest.decodeScene(bytes,2);
        reject(() -> UpdateManifest.decodeScene(bytes,1));
        reject(() -> UpdateManifest.validateScene(scene,1));
        int peak=0, cube=0;
        for (int i=31;i<scene.length;i+=33) {
            if (scene[i]==264) ++peak;
            if (scene[i]==1) ++cube;
        }
        require(peak == 6 && cube == 12, "binding counts");
        float[] tri = new float[54];
        for (int code=0;code<=515;++code) {
            tri[31]=tri[42]=tri[53]=code;
            if (code>1 && code<256) reject(() -> UpdateManifest.validateScene(tri,64));
            else {
                int needed = code<=1 ? code : (code-256)/4;
                UpdateManifest.validateScene(tri,Math.max(1,needed));
                if (needed>1) reject(() -> UpdateManifest.validateScene(tri,needed-1));
            }
        }
        for (int actor=1;actor<=16;actor++) {
            for (int material=0;material<1024;material++) {
                tri[31]=tri[42]=tri[53]=actor*1024+material;
                if (material < 256 || material > 515) reject(() -> UpdateManifest.validateScene(tri,64));
                else UpdateManifest.validateScene(tri,Math.max(1,(material-256)/4));
            }
        }
        tri[31]=tri[42]=tri[53]=16*1024+515;
        reject(() -> UpdateManifest.validateScene(tri,63));
        tri[31]=15*1024+515;
        reject(() -> UpdateManifest.validateScene(tri,64));
        for (float bad : new float[]{-1,0.5f,264.25f,516,17*1024+256,16*1024+258.5f,Float.NaN,Float.NEGATIVE_INFINITY}) {
            tri[31]=tri[42]=tri[53]=bad;
            reject(() -> UpdateManifest.validateScene(tri,64));
        }
        for (int lane : new int[]{31,42,53}) {
            tri[31]=tri[42]=tri[53]=1;
            tri[lane]=263;
            reject(() -> UpdateManifest.validateScene(tri,64));
        }
    }

    private static BundleStore.Source from(String release) {
        return (name,limit) -> {
            Path item = name.equals("bundle.txt") ? dir.resolve(release+".txt") : dir.resolve("feed").resolve(name);
            byte[] data=Files.readAllBytes(item);
            require(data.length<=limit,"transport length");
            return data;
        };
    }

    private static BundleStore open(Path parent) throws Exception {
        return new BundleStore(parent,"layers",key,ignored -> {});
    }

    private static void bundles() throws Exception {
        Path parent = Files.createDirectory(dir.resolve("store"));
        BundleStore store = open(parent);
        store.refresh(from("main"));
        store.commit(store.next());
        require(store.next().texture.layers==2 && store.next().catalog.group.equals("main"),"base");
        store.refresh(from("night"));
        store.commit(store.next());
        Path cache;
        try (var entries=Files.list(parent)) { cache=entries.findFirst().orElseThrow(); }
        Path active=cache.resolve("active.bpk");
        byte[] saved=Files.readAllBytes(active);
        for (String bad : new String[]{"mismatch","fixed","mixed","malformed"}) {
            reject(() -> store.refresh(from(bad)));
            require(Arrays.equals(saved,Files.readAllBytes(active)) && store.next().index.version==2, "mutated descriptor");
            require(open(parent).next().catalog.group.equals("night"), "missing offline generation");
        }
        BundleStore sprites = new BundleStore(parent,"layers",key,"",true,ignored -> {});
        require(sprites.next()==null, "sprite cache reads 3D assets");
        reject(() -> sprites.refresh(from("night")));
        require(sprites.next()==null && open(parent).next().index.version==2, "incompatible sprite update");
        // Simulate importing an old, signed but incompatible descriptor with all matching chunks.
        String index=Files.readString(dir.resolve("mismatch.txt"));
        String catalog=Files.readString(dir.resolve("feed").resolve(index.split(":")[2]+".becat"));
        for (String line : catalog.split("\n")) {
            if (!line.startsWith("A:")) continue;
            String name=line.split(":")[4]+".bechunk";
            Files.copy(dir.resolve("feed").resolve(name),cache.resolve(name),java.nio.file.StandardCopyOption.REPLACE_EXISTING);
        }
        Files.writeString(active,index+"\n"+catalog);
        java.util.List<String> log = new java.util.ArrayList<>();
        BundleStore incompatible = new BundleStore(parent,"layers",key,log::add);
        require(incompatible.next()==null && log.contains("invalid local generation: IllegalArgumentException"),
                "offline accepted incompatible pair or failed before pairing: " + log);
    }

    public static void main(String[] args) throws Exception {
        dir=Path.of(args[0]);
        key=Base64.getEncoder().encodeToString(Files.readAllBytes(dir.resolve("public.der")));
        textures();
        scenes();
        bundles();
        System.out.println("Android BTX2, full code range, signed BPK1/BPK2 layer pairing, recovery and "
                + negative + " negative cases passed");
    }
}
