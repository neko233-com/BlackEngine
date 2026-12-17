package com.blackengine.player;

import java.io.IOException;
import java.io.ByteArrayInputStream;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.Arrays;
import java.util.Base64;
import java.util.ArrayList;

/** Shared validator and migration checks. Transition vectors run against JNI on MuMu, not a mock. */
public final class BehaviorTest {
    private static int negative;
    private static Path fixture;
    private static String key;

    private interface Action { void run() throws Exception; }

    private static void require(boolean condition, String why) {
        if (!condition) throw new AssertionError(why);
    }

    private static void reject(Action action) throws Exception {
        try { action.run(); }
        catch (IllegalArgumentException | SecurityException | IOException expected) {
            ++negative;
            return;
        }
        throw new AssertionError("invalid table accepted");
    }

    private static void malformed(float[] scene, int index, float value) throws Exception {
        float[] bad=scene.clone();
        bad[index]=value;
        reject(() -> UpdateManifest.validateScene(bad,2));
    }

    private static void shapes(float[] scene) throws Exception {
        require(PlayerBehavior.vertexStart(scene)==120 && (scene.length-120)/33==32,"included table in geometry");
        reject(() -> UpdateManifest.validateScene(Arrays.copyOf(scene,54),2));
        reject(() -> UpdateManifest.validateScene(Arrays.copyOf(scene,120),2));
        reject(() -> UpdateManifest.validateScene(scene,1));
        float[] empty=scene.clone();
        Arrays.fill(empty,24,120,0);
        reject(() -> UpdateManifest.validateScene(empty,2));
        for (int i=22; i<120; i++) {
            for (float bad : new float[]{Float.POSITIVE_INFINITY,Float.NaN,1.5f}) malformed(scene,i,bad);
        }
        for (int i : new int[]{22,23,24}) {
            malformed(scene,i,0);
            malformed(scene,i,-1);
            malformed(scene,i,65536);
        }
        for (int i : new int[]{23,25,26,33,34,41,42,44}) malformed(scene,i,99);
        for (int i : new int[]{25,26,43,44}) {
            malformed(scene,i,-1);
            malformed(scene,i,65536);
        }
        malformed(scene,32,10);
        malformed(scene,32,1);
        malformed(scene,32,0);
        malformed(scene,43,0);
        malformed(scene,44,0);
        malformed(scene,27,1);
        malformed(scene,28,10);
        for (int i=48; i<120; i++) malformed(scene,i,1);
        malformed(scene,29,-31);
        malformed(scene,29,31);
        malformed(scene,30,-2);
        malformed(scene,30,16777216);
        malformed(scene,31,-10001);
        malformed(scene,31,10001);
        malformed(scene,120,PlayerBehavior.MAGIC);
        malformed(scene,130,2);
        float[] full=empty.clone();
        full[22]=full[23]=65535;
        for (int i=24; i<120; i+=8) {
            full[i]=i==112 ? 65535 : i;
            full[i+1]=65535;
            full[i+2]=24;
            full[i+3]=65535;
            full[i+4]=full[i];
            full[i+5]=i==112 ? -30 : 30;
            full[i+6]=16777215;
            full[i+7]=i==112 ? -10000 : 10000;
        }
        UpdateManifest.validateScene(full,2);
    }

    private static void migration(float[] main, float[] night) {
        PlayerBehavior player=new PlayerBehavior((a,b,c,d,e,f,g,h) -> { throw new AssertionError("unexpected step"); });
        require(!player.bind(main) && player.id()==10 && player.age()==0 && player.phase()==0,"initial");
        require(player.bind(night) && player.id()==10,"same key");
        require(!player.bind(night,true) && player.id()==30,"cold restore");
        float[] different=main.clone();
        different[22]=28;
        require(!player.bind(different) && player.id()==10,"changed key");
        float[] removed=different.clone();
        removed[23]=20;
        removed[24]=5;
        removed[33]=removed[41]=removed[44]=5;
        UpdateManifest.validateScene(removed,2);
        require(!player.bind(removed) && player.id()==20,"removed ID");
        require(!player.bind(new float[54]) && !player.active(),"no table");
    }

    private static BundleStore.Source origin(String version) {
        Path feed=fixture.resolve("feed");
        return (name,limit) -> {
            byte[] bytes=Files.readAllBytes(feed.resolve(name.equals("bundle.txt") ? version+".txt" : name));
            require(bytes.length<=limit,"transport bounds");
            return bytes;
        };
    }

    private static float[] independent(String version) throws Exception {
        Path single=fixture.resolve("single");
        UpdateManifest manifest=new UpdateManifest(Files.readAllBytes(single.resolve(version+".txt")),key,"BE2");
        return manifest.verifyScene(Files.readAllBytes(single.resolve(manifest.digest+".bemesh")));
    }

    private static void bundledScene(float[] expected) throws Exception {
        byte[] data=Files.readAllBytes(fixture.resolve("main.bemesh"));
        String digest=UpdateManifest.sha256(data);
        int n=data.length;
        float[] decoded=UpdateManifest.bundledScene(new ByteArrayInputStream(data),n,digest,2);
        require(Arrays.equals(decoded,expected),"bundled BE2 differs from signed scene");
        reject(() -> UpdateManifest.bundledScene(new ByteArrayInputStream(data),n,"stale",2));
        reject(() -> UpdateManifest.bundledScene(new ByteArrayInputStream(data),n,digest,1));
        reject(() -> UpdateManifest.bundledScene(new ByteArrayInputStream(data,0,n-1),n,digest,2));
        reject(() -> UpdateManifest.bundledScene(new ByteArrayInputStream(Arrays.copyOf(data,n+1)),n,digest,2));
        reject(() -> UpdateManifest.bundledScene(new ByteArrayInputStream(data),Integer.MAX_VALUE,digest,2));
        reject(() -> UpdateManifest.bundledScene(new ByteArrayInputStream(data),n-1,digest,2));
        Arrays.fill(data,480,484,(byte)255); // NaN in the first real vertex, even with a matching digest
        reject(() -> UpdateManifest.bundledScene(new ByteArrayInputStream(data),n,UpdateManifest.sha256(data),2));
    }

    private static void signed() throws Exception {
        Path parent=Files.createDirectory(fixture.resolve("store"));
        BundleStore store=new BundleStore(parent,"BE4",key,ignored -> {});
        for (String name : new String[]{"main","night"}) {
            store.refresh(origin(name));
            store.commit(store.next());
            require(Arrays.equals(independent(name),21,120,store.next().mesh,21,120),"different independent behavior");
        }
        Path cache;
        try (var entries=Files.list(parent)) { cache=entries.findFirst().orElseThrow(); }
        Path active=cache.resolve("active.bpk");
        byte[] saved=Files.readAllBytes(active);
        for (String name : new String[]{"target","padding","deadline"}) {
            reject(() -> independent(name));
            reject(() -> store.refresh(origin(name)));
            require(Arrays.equals(saved,Files.readAllBytes(active)) && store.next().index.version==2,"lost active");
            BundleStore old=new BundleStore(parent,"BE4",key,ignored -> {});
            require(old.next().mesh[23]==30,"wrong offline initial");
        }
        Path feed=fixture.resolve("feed");
        String index=Files.readString(feed.resolve("deadline.txt"));
        String catalog=Files.readString(feed.resolve(index.split(":")[2]+".becat"));
        Files.writeString(active,index+"\n"+catalog);
        var logs=new ArrayList<String>();
        BundleStore damaged=new BundleStore(parent,"BE4",key,logs::add);
        require(damaged.next()==null && logs.contains("invalid local generation: IllegalArgumentException"),
                "invalid offline table passed or failed before validation");
    }

    public static void main(String[] args) throws Exception {
        fixture=Path.of(args[0]);
        key=Base64.getEncoder().encodeToString(Files.readAllBytes(fixture.resolve("public.der")));
        float[] main=UpdateManifest.decodeScene(Files.readAllBytes(fixture.resolve("main.bemesh")),2);
        float[] night=UpdateManifest.decodeScene(Files.readAllBytes(fixture.resolve("night.bemesh")),2);
        bundledScene(main);
        shapes(main);
        migration(main,night);
        signed();
        System.out.println("Android behavior table, migration, independent + bundled recovery and "
                + negative + " negative cases passed");
    }
}
