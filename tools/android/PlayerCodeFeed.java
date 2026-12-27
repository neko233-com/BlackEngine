package com.blackengine.player;

import android.content.Context;
import android.util.Log;
import java.io.ByteArrayOutputStream;
import java.io.FileNotFoundException;
import java.io.IOException;
import java.io.InputStream;
import java.net.URI;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.LinkOption;
import java.nio.file.Path;
import java.util.Base64;
import java.util.concurrent.Executors;
import java.util.concurrent.ScheduledExecutorService;
import java.util.concurrent.TimeUnit;
import java.util.concurrent.atomic.AtomicReference;

/** Opaque HTTPS transfer. Wang's protected engine owns trust, durability and activation. */
final class PlayerCodeFeed {
    final byte[] publisher, product, channel, directory;
    final long epoch;
    private final String base, leaf;
    private final AtomicReference<Offer> pending=new AtomicReference<>();
    private ScheduledExecutorService network;
    private volatile boolean ready;
    private volatile String lastAccepted="";

    static final class Offer {
        final byte[] wire;
        final String digest;
        Offer(byte[] wire,String digest){this.wire=wire;this.digest=digest;}
    }

    static PlayerCodeFeed load(Context context) {
        try (InputStream stream=context.getAssets().open("signed-code/client.txt")) {
            ByteArrayOutputStream result=new ByteArrayOutputStream();
            byte[] buffer=new byte[1024];
            int count;
            while((count=stream.read(buffer))!=-1){
                if(count>2048-result.size())throw new IOException("oversize code channel");
                result.write(buffer,0,count);
            }
            return new PlayerCodeFeed(context,new String(result.toByteArray(),StandardCharsets.US_ASCII).split("\n",-1));
        } catch (FileNotFoundException absent) { return null; }
        catch (Exception failure) { throw new IllegalStateException("Invalid signed code channel",failure); }
    }

    private PlayerCodeFeed(Context context,String[] fields) throws Exception {
        if(fields.length!=6 || !fields[0].equals("be.android-protected-code/1") || !fields[2].equals(context.getPackageName()) ||
            fields[2].length()>96 || !fields[2].matches("[a-z][a-z0-9]{0,31}(?:\\.[a-z][a-z0-9]{0,31}){2,}") ||
            !fields[3].matches("[a-z][a-z0-9_-]{0,31}")) throw new SecurityException("signed code identity");
        URI url=new URI(fields[1]);
        if(!"https".equals(url.getScheme()) || url.getHost()==null || url.getUserInfo()!=null ||
                url.getQuery()!=null || url.getFragment()!=null)throw new SecurityException("signed code HTTPS URL");
        int slash=fields[1].lastIndexOf('/');
        base=fields[1].substring(0,slash);
        leaf=fields[1].substring(slash+1);
        if(!leaf.matches("[a-zA-Z0-9][a-zA-Z0-9._-]{0,127}") || url.getRawPath().isEmpty())
            throw new SecurityException("signed code filename");
        publisher=Base64.getDecoder().decode(fields[4]);
        epoch=Long.parseLong(fields[5]);
        if(publisher.length!=32 || epoch<=0)throw new SecurityException("signed code publisher or epoch");
        product=fields[2].getBytes(StandardCharsets.US_ASCII);
        channel=fields[3].getBytes(StandardCharsets.US_ASCII);
        // Mirrors share a floor. Keep the directory tied to identity, not the URL.
        String scope=UpdateManifest.sha256((fields[2]+"\n"+fields[3]+"\n"+fields[4]).getBytes(StandardCharsets.US_ASCII));
        Path state=context.getNoBackupFilesDir().toPath().resolve("wang-signed-"+scope);
        Files.createDirectories(state);
        if(!Files.isDirectory(state,LinkOption.NOFOLLOW_LINKS))throw new IOException("signed code state directory");
        android.system.Os.chmod(state.toString(),0700);
        directory=state.toAbsolutePath().toString().getBytes(StandardCharsets.UTF_8);
    }

    void start() {
        if(network!=null)return;
        network=Executors.newSingleThreadScheduledExecutor(r -> new Thread(r,"BE-WBC-Feed"));
        network.scheduleWithFixedDelay(() -> {
            if(!ready || pending.get()!=null)return;
            try {
                byte[] wire=PlayerUpdate.downloadBounded(base,leaf,67109120,false);
                String hash=UpdateManifest.sha256(wire);
                if(ready && !lastAccepted.equals(hash))pending.compareAndSet(null,new Offer(wire,hash));
            } catch(Exception failure){Log.w("BlackEngine","Signed WBC feed unavailable: "+failure.getClass().getSimpleName());}
        },0,60,TimeUnit.SECONDS);
    }

    void stop(){if(network!=null){network.shutdownNow();network=null;}}

    void opened(){ready=true;}

    void closed(){ready=false;pending.set(null);}

    Offer take(){return pending.getAndSet(null);}

    void accepted(Offer offer,long epoch){
        lastAccepted=offer.digest;
        Log.i("BlackEngine","Wang signed WBC active epoch="+epoch);
    }
}
