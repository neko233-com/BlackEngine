package com.blackengine.player;

import java.nio.file.Files;
import java.nio.file.Path;
import java.util.Base64;

/** One key and identical bytes. The locally bound domain must be the only differentiator. */
public final class ScopeTest {
    private static final String HOME = "com.example.game.dev", OTHER = "com.example.game";
    private static Path fixture;
    private static String key;
    private static int rejected;
    interface Action { void run() throws Exception; }

    private static void reject(Action test) throws Exception {
        try { test.run(); }
        catch (SecurityException refused) { ++rejected; return; }
        throw new AssertionError("accepted foreign manifest");
    }

    private static UpdateManifest verify(int version, String kind, String file, String id) throws Exception {
        byte[] bytes = Files.readAllBytes(fixture.resolve("v"+version).resolve(file+".txt"));
        UpdateManifest result = new UpdateManifest(bytes,key,kind,id);
        if (result.version != version) throw new AssertionError("wrong version");
        return result;
    }

    private static BundleStore open(String id) throws Exception {
        return new BundleStore(fixture.resolve("device"),"same-origin",key,"",false,id,msg -> {});
    }

    private static BundleStore.Source from(int version, boolean headOnly) {
        return (name,limit) -> {
            if (headOnly && !name.equals("bundle.txt")) throw new AssertionError("fetched catalog before verification");
            byte[] data = Files.readAllBytes(fixture.resolve("v"+version).resolve(name));
            if (data.length>limit) throw new AssertionError("oversize fixture");
            return data;
        };
    }

    private static BundleStore player(String id) throws Exception {
        return new BundleStore(fixture.resolve("device"),"same-origin",key,"",false,id,true,msg -> {});
    }

    private static void particles() throws Exception {
        String id = Files.readString(fixture.resolve("project-id"));
        BundleStore client = player(id);
        reject(() -> open(HOME).refresh(from(3,true)));
        client.refresh(from(3,false));
        int[] expected = {1,0,2147483646,7,33,18,-123,890,15,0x0100A3};
        if (!java.util.Arrays.equals(client.next().catalog.emitter(),expected)) throw new AssertionError("publisher ABI");
        client.commit(client.next());
        if (open(id).next()!=null) throw new AssertionError("restored enabled effect into stripped binary");
        client.refresh(from(4,false));
        // Simulate a restart removing the prepared, uncommitted descriptor.
        if (player(id).next().index.version!=3) throw new AssertionError("published too early");
        try { client.commit(client.next()); throw new AssertionError("accepted missing candidate"); }
        catch (java.io.IOException expectedFailure) { client.reject(client.next()); }
        if (client.next().index.version!=3 || player(id).next().index.version!=3) throw new AssertionError("lost last good effect");
        client.refresh(from(4,false));
        client.commit(client.next());
        expected[1] = 1;
        if (!java.util.Arrays.equals(player(id).next().catalog.emitter(),expected)) throw new AssertionError("offline BPK4");
        client.refresh(from(5,false));
        client.commit(client.next());
        if (open(id).next().catalog.emitter()!=null) throw new AssertionError("removed effect did not revert to baked settings");
        System.out.println("Android project publisher BPK4, interrupted commit, offline recovery and BPK3 fallback passed");
    }

    public static void main(String[] args) throws Exception {
        fixture = Path.of(args[0]);
        key = Base64.getEncoder().encodeToString(Files.readAllBytes(fixture.resolve("public.der")));
        String[] files = {"manifest","scene","texture","bundle","audio"};
        for (int i=0; i<files.length; ++i) {
            String kind = "BE"+(i+1), file = files[i];
            String hash = verify(1,kind,file,HOME).digest;
            if (!hash.equals(verify(90,kind,file,OTHER).digest) || !hash.equals(verify(91,kind,file,"").digest) ||
                !hash.equals(verify(2,kind,file,HOME).digest)) throw new AssertionError("changed fixture bytes");
            reject(() -> verify(1,kind,file,""));
            reject(() -> verify(1,kind,file,OTHER));
            reject(() -> verify(90,kind,file,HOME));
            reject(() -> verify(91,kind,file,HOME));
        }
        BundleStore legacy = open("");
        legacy.refresh(from(91,false));
        legacy.commit(legacy.next());
        BundleStore home = open(HOME);
        if (home.next()!=null) throw new AssertionError("legacy cache restored");
        home.refresh(from(1,false));
        home.commit(home.next());
        for (int version : new int[]{90,91}) {
            reject(() -> home.refresh(from(version,true)));
            if (home.next().index.version!=1 || open(HOME).next().index.version!=1)
                throw new AssertionError("invalid release changed active or persisted generation");
        }
        home.refresh(from(2,false));
        home.commit(home.next());
        reject(() -> home.refresh(from(1,true)));
        if (open(HOME).next().index.version!=2 || open("").next().index.version!=91 || open(OTHER).next()!=null)
            throw new AssertionError("invalid scoped or legacy cache");
        particles();
        System.out.println("Android BEP1: five scoped kinds; independent floors and "+rejected+" negative cases passed");
    }
}
