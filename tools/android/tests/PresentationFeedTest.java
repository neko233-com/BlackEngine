package com.blackengine.player;

import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.Paths;
import java.util.Base64;

final class PresentationFeedTest {
    private static final String APP="com.blackengine.androidverify";
    private static void check(boolean value){if(!value)throw new AssertionError("presentation invariant failed");}
    private static byte[] read(Path path,int limit) throws Exception {
        check(Files.size(path)<=limit);
        return Files.readAllBytes(path);
    }
    private static void reject(PresentationFeed feed,PresentationFeed.Fetch source) throws Exception {
        boolean rejected=false;
        try{feed.refresh(source);}catch(SecurityException failure){rejected=true;}
        check(rejected && feed.offer()==null);
    }

    public static void main(String[] args) throws Exception {
        Path root=Paths.get(args[0]);
        String key=Base64.getEncoder().encodeToString(Files.readAllBytes(root.resolve("public.der")));
        PresentationFeed.Fetch first=(name,limit)->read(root.resolve("v1").resolve(name),limit);
        PresentationFeed.Fetch second=(name,limit)->read(root.resolve("v2").resolve(name),limit);
        Path store=root.resolve("cache");
        PresentationFeed receiver=new PresentationFeed(store,APP,"main",key);
        check(receiver.restore()==null);
        reject(new PresentationFeed(store,"com.blackengine.foreign","main",key),first);
        reject(new PresentationFeed(store,APP,"other",key),first);
        reject(receiver,(name,limit)->{
            byte[] bytes=first.get(name,limit);
            if(!name.endsWith(".txt"))bytes[0]^=1;
            return bytes;
        });
        receiver.refresh(first);
        PresentationFeed.Cohort one=receiver.offer();
        check(one.version==1 && receiver.restore()==null);
        receiver.commit(one); receiver.finish(one);
        check(receiver.restore().version==1);
        receiver.refresh(first); check(receiver.offer()==null);
        PresentationFeed contender=new PresentationFeed(store,APP,"main",key);
        check(contender.restore().version==1);
        contender.refresh(second);
        receiver.refresh(second);
        PresentationFeed.Cohort two=receiver.offer();
        check(two.version==2);
        receiver.commit(two);receiver.finish(two);
        boolean refused=false;
        try { contender.commit(contender.offer()); } catch (SecurityException stale) { refused=true; }
        check(refused);
        check(new PresentationFeed(store,APP,"main",key).restore().version==2);
        System.out.println("android-presentation-receipt-scope-integrity-and-floor-ok");
    }
}
