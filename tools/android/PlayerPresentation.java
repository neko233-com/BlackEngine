package com.blackengine.player;

import android.content.Context;
import android.content.res.AssetManager;
import java.io.ByteArrayOutputStream;
import java.io.FileNotFoundException;
import java.io.IOException;
import java.io.InputStream;
import java.nio.charset.StandardCharsets;
import java.util.Locale;
import java.util.concurrent.Executors;
import java.util.concurrent.ScheduledExecutorService;
import java.util.concurrent.TimeUnit;
import java.util.function.Consumer;

/** The game owner keeps one active Wang handle. RHI receives only reusable frame values. */
final class PlayerPresentation {
    private static final String TAG="BlackEngine";
    private static native long open(byte[] archive);
    private static native long create(long vm);
    private static native long prepare(long vm,long current,byte[] timeline,byte[] director,byte[] post);
    private static native boolean grade(long vm,long current,int[] values);
    private static native boolean frame(long vm,long current,int ticks,int signals,int score,int language,float[] output);
    private static native int caption(long vm,long current,byte[] output);
    private static native void release(long vm,long snapshot);
    private static native void shutdown(long vm);

    private final AssetManager assets;
    private final PresentationFeed feed;
    private final String url, archiveDigest;
    private final int[] post=new int[11], candidateGrade=new int[9];
    private final float[] sampled=new float[19], candidateFrame=new float[19];
    private final byte[] text=new byte[4096], lastText=new byte[4096];
    private final Consumer<String> subtitle;
    private final int language;
    private ScheduledExecutorService worker;
    private volatile boolean ready;
    private long vm, active;
    private int revision, lastLength, rejected;
    private boolean sampledValid;

    static PlayerPresentation load(Context context, Consumer<String> subtitle) {
        final String name="presentation/client.txt";
        final byte[] config;
        try (InputStream input=context.getAssets().open(name)) { config=read(input,2048); }
        catch (FileNotFoundException absent) { return null; }
        catch (IOException failure) { throw new IllegalStateException("Cannot read configured presentation channel",failure); }
        try {
            return new PlayerPresentation(context,new String(config,StandardCharsets.US_ASCII).split("\n",-1),subtitle);
        } catch (Exception failure) { throw new IllegalStateException("Invalid presentation channel",failure); }
    }

    private PlayerPresentation(Context context,String[] fields,Consumer<String> subtitle) throws Exception {
        if (fields.length!=7 || !fields[0].equals("be.android-presentation/1") || !fields[4].matches("[a-f0-9]{64}") ||
                !fields[5].equals(context.getPackageName())) throw new SecurityException("presentation package identity");
        java.net.URI base=new java.net.URI(fields[1]);
        if (!"https".equals(base.getScheme()) || base.getHost()==null || base.getUserInfo()!=null ||
                base.getQuery()!=null || base.getFragment()!=null || fields[1].endsWith("/")) {
            throw new SecurityException("presentation HTTPS origin");
        }
        String[] ints=fields[6].split(",",-1);
        if(ints.length!=9)throw new IOException("presentation profile length");
        int[] basePost=new int[9];
        for(int i=0;i<ints.length;i++)basePost[i]=Integer.parseInt(ints[i]);
        validateGrade(basePost);
        copyGrade(basePost);
        assets=context.getAssets();
        archiveDigest=fields[4];
        feed=new PresentationFeed(context.getNoBackupFilesDir().toPath(),fields[5],fields[2],fields[3]);
        this.subtitle=subtitle;
        url=fields[1];
        Locale current=Locale.getDefault();
        language=!"zh".equals(current.getLanguage()) ? 0 :
                ("Hant".equals(current.getScript()) || "TW".equals(current.getCountry()) || "HK".equals(current.getCountry()) ? 2 : 1);
    }

    private static byte[] read(InputStream source,int limit) throws IOException {
        ByteArrayOutputStream data=new ByteArrayOutputStream();
        byte[] buffer=new byte[4096];
        int count;
        while((count=source.read(buffer))!=-1){
            if(count>limit-data.size())throw new IOException("oversize mounted presentation asset");
            data.write(buffer,0,count);
        }
        return data.toByteArray();
    }

    void start() {
        if(worker!=null)return;
        worker=Executors.newSingleThreadScheduledExecutor(r -> new Thread(r,"BE-Presentation-Feed"));
        worker.scheduleWithFixedDelay(() -> {
            if(!ready)return;
            try { feed.refresh((part,limit) -> PlayerUpdate.downloadBounded(url,part,limit,false)); }
            catch (Exception failure) { GameLogger.w(TAG,"Presentation feed unavailable: "+failure.getClass().getSimpleName()); }
        },0,5,TimeUnit.SECONDS);
    }

    void stop() {
        if(worker!=null){worker.shutdownNow();worker=null;}
    }

    void openRuntime() {
        if(vm!=0)return;
        try (InputStream stream=assets.open("presentation/runtime.wanglib")) {
            byte[] data=read(stream,4*1024*1024);
            if(!archiveDigest.equals(UpdateManifest.sha256(data)))throw new SecurityException("presentation runtime digest");
            vm=open(data);
            if(vm==0 || (active=create(vm))==0)throw new IOException("cannot open bundled Wang presentation runtime");
        } catch (Exception failure) { throw new IllegalStateException("Presentation runtime unavailable",failure); }
        try {
            PresentationFeed.Cohort cached=feed.restore();
            if(cached!=null)install(cached,true);
            ready=true;
        } catch (Exception failure) {
            GameLogger.w(TAG,"Presentation receipt rejected; retained packaged profile: "+failure.getClass().getSimpleName());
        }
    }

    boolean renderTick(int ticks,int signals,int score,float[] camera,int[] values) {
        if(ticks>0){
            PresentationFeed.Cohort next=feed.offer();
            if(next!=null){
                try { if(next.version!=rejected)install(next,false); }
                catch (Exception failure) {
                    if(failure instanceof IllegalArgumentException)rejected=next.version;
                    GameLogger.w(TAG,"Presentation candidate rejected; keeping v"+revision+": "+failure.getClass().getSimpleName());
                } finally { feed.finish(next); }
            }
            if(revision>0 && frame(vm,active,ticks,signals,score,language,candidateFrame) && validFrame(candidateFrame)){
                System.arraycopy(candidateFrame,0,sampled,0,sampled.length);
                sampledValid=true;
                updateCaption();
            }
        }
        if(sampledValid && sampled[0]==0){
            post[9]=(int)sampled[1]; post[10]=(int)sampled[2];
            if(camera!=null)System.arraycopy(sampled,3,camera,0,camera.length);
        }else{post[9]=post[10]=0;}
        System.arraycopy(post,0,values,0,post.length);
        return camera!=null && sampledValid && sampled[0]==0;
    }

    private static void validateGrade(int[] values){
        int[] low={0,-128,0,0,0,0,0,0,0}, high={1,128,512,256,256,256,255,256,1};
        for(int i=0;i<9;i++)if(values[i]<low[i] || values[i]>high[i])throw new IllegalArgumentException("presentation grade");
    }

    private void copyGrade(int[] values){
        System.arraycopy(values,1,post,0,8);
        post[8]=values[0];
    }

    private static boolean validFrame(float[] values){
        return (values[0]==0 || values[0]==1) && values[1]==(int)values[1] && values[1]>=0 && values[1]<=16777215 &&
                values[2]==(int)values[2] && values[2]>=0 && values[2]<=256;
    }

    private void install(PresentationFeed.Cohort next,boolean offline) throws Exception {
        long candidate=prepare(vm,active,next.timeline,next.director,next.post);
        if(candidate==0)throw new IllegalArgumentException("presentation assets");
        try {
            if(!grade(vm,candidate,candidateGrade) || !frame(vm,candidate,0,0,0,language,candidateFrame) || !validFrame(candidateFrame)){
                throw new IllegalArgumentException("presentation candidate frame");
            }
            validateGrade(candidateGrade);
            if(!offline)feed.commit(next);
            copyGrade(candidateGrade);
            long replaced=active;
            active=candidate;
            candidate=0;
            release(vm,replaced);
            revision=next.version;
            System.arraycopy(candidateFrame,0,sampled,0,sampled.length);
            sampledValid=true;
            updateCaption();
            GameLogger.i(TAG,"BEPRES1 active v"+revision);
        } finally { if(candidate!=0)release(vm,candidate); }
    }

    private void updateCaption() {
        int length=sampled[0]!=0 ? 0 : caption(vm,active,text);
        if(length<0)return;
        if(length==lastLength){
            int index=0;
            while(index<length && text[index]==lastText[index])++index;
            if(index==length)return;
        }
        lastLength=length;
        System.arraycopy(text,0,lastText,0,length);
        subtitle.accept(new String(text,0,length,StandardCharsets.UTF_8));
    }

    void closeRuntime() {
        ready=false;
        if(active!=0){release(vm,active);active=0;}
        if(vm!=0){shutdown(vm);vm=0;}
    }
}
