package com.blackengine.player;

import android.content.res.AssetManager;
import java.io.ByteArrayOutputStream;
import java.io.IOException;
import java.io.InputStream;

/** One Wang instance per Activity. Kept across native window changes, pauses and BE2 / BE4 generations. */
final class PlayerGame {
    static final int LEFT=1, RIGHT=2, FORWARD=4, BACK=8, CCW=16, CW=32, PICKUP=64, RESET=128;
    private static native int sprites(long game, int width, int height, java.nio.ByteBuffer batch);
    private static native long create(byte[] bytecode, boolean sprites);
    private static native long createProtected(byte[] bytecode,boolean sprites,byte[] publisher,byte[] product,
            byte[] channel,byte[] directory,long minimumEpoch);
    private static native long applySignedCode(long game,byte[] payload);
    private static native boolean setSpeed(long game, int speed);
    private static native byte[] logs(long game, int mask);
    private static native byte[] viewCommands(long game, long packet, long date);
    byte[] hud(long packet,long date) { return viewCommands(handle,packet,date); }
    private static native void sample(long game, int ticks, int buttons, float[] output);
    private static native void destroy(long game);
    private static native int indirect(long game);
    private static native float angle(long game, long elapsed);
    private static native long transition(long game, long cursor, long ticks, long event, long after,
                                          long next, long primary, long secondary, long speed);

    int light() { return indirect(handle); }
    float yaw(long elapsed) { return angle(handle, elapsed); }
    long behaviorStep(long cursor, long ticks, long event, long after, long next, long primary, long secondary, long speed) {
        return transition(handle,cursor,ticks,event,after,next,primary,secondary,speed);
    }

    // Only the game owner may access Wang Embed, including setup and destruction.
    private long handle, fraction;
    private final AssetManager assets;
    private PlayerCodeFeed code;
    long emitter;
    int particleSpace;
    private int speed;
    final PlayerInput input = new PlayerInput(PlayerConfig.SPRITES, PlayerConfig.GAMEPAD_MAP, PlayerConfig.KEYBOARD_MAP);
    final float[] poses = new float[17*4];
    int buttons, lastButtons, ticks;
    long steps;

    PlayerGame(AssetManager assets) { this.assets=assets; }

    private byte[] gameplayBytecode() {
        try (InputStream input=assets.open("modules/gameplay.wanglib");
             ByteArrayOutputStream output=new ByteArrayOutputStream()) {
            byte[] buffer=new byte[65536];
            int read;
            while ((read=input.read(buffer))!=-1) {
                if (output.size()+read>16*1024*1024) throw new IllegalStateException("Oversize gameplay.wanglib");
                output.write(buffer,0,read);
            }
            byte[] bytes=output.toByteArray();
            if (bytes.length<8) throw new IllegalStateException("Empty gameplay.wanglib");
            return bytes;
        } catch (IOException error) {
            throw new IllegalStateException("Cannot read native gameplay.wanglib",error);
        }
    }

    int particleMode() { return PlayerConfig.PARTICLES ? ParticleBatch.mode(handle) : 0; }

    void pointers(int mask) { input.pointers(mask); }

    void open(boolean verify) {
        open(verify,null);
    }

    void open(boolean verify,PlayerCodeFeed publisher) {
        if (handle != 0) return;
        code=publisher;
        byte[] archive=gameplayBytecode();
        handle = code==null ? create(archive,PlayerConfig.SPRITES) : createProtected(archive,PlayerConfig.SPRITES,
                code.publisher,code.product,code.channel,code.directory,code.epoch);
        if (handle == 0) throw new IllegalStateException("Wang BEGameCreate failed");
        GameLogger.i("BlackEngine","Wang Embed WBC gameplay ready");
        if (PlayerConfig.PARTICLES) {
            emitter = ParticleBatch.create(handle);
            if (emitter == 0) throw new IllegalStateException("Wang emitter initialization failed");
            particleSpace = ParticleBatch.space(emitter);
            if (particleSpace != particleMode() || (particleSpace != 2 && (particleSpace != 1 || PlayerConfig.SPRITES)))
                throw new IllegalStateException("Invalid Wang particle space");
        }
        if(code!=null)code.opened();
        step(0,0);
        if (verify && PlayerConfig.SPRITES) {
            if (poses[4] != 64) throw new IllegalStateException("Wrong sprite spawn");
            for (int i=0;i<3;i++) step(8,RIGHT);
            if (Math.abs(poses[4]-82.4f)>0.1f) throw new IllegalStateException("Wrong sprite movement: " + state());
            step(1,RESET);
            if (poses[4] != 64) throw new IllegalStateException("Sprite reset failed");
        } else if (verify) { // Explicit reference-project probe only; no assumed coordinates in ordinary builds.
            expect(0f,0f,false);
            for (int i=0;i<3;i++) step(8,RIGHT);
            expect(1.92f,0f,false);
            step(1,PICKUP);
            expect(1.92f,1f,true);
            step(1,RESET);
            step(0,0);
            expect(0f,0f,false);
        }
    }

    // Called on the game owner at a frame boundary.
    // Live BPQ1 quality receipt: [tier, mask, 14 canonical values] or null.
    int[] quality;

    void setSpeed(int speed) {
        if (!setSpeed(handle,speed)) throw new IllegalStateException("Wang BEGameSpeed failed");
        if (PlayerConfig.PARTICLES) this.speed = speed;
    }

    // A tap may split a frame in two. Advance after each successful Wang
    // sample so a reset or 2D level-up partway through a frame is respected.
    void step(int count, int keys) {
        sample(handle,count,keys,poses);
        GameLogger.receive(logs(handle,GameLogger.mask));
        if (PlayerConfig.PARTICLES && !ParticleBatch.advance(emitter,count,keys,speed,poses[0]))
            throw new IllegalStateException("Wang particle simulation failed");
    }

    int sprites(int width, int height, java.nio.ByteBuffer batch) {
        int count = sprites(handle,width,height,batch);
        if (count <= 0 || count > 1024) throw new IllegalStateException("Invalid Wang sprite batch");
        return count;
    }

    private void expect(float x, float score, boolean hidden) {
        if (Math.abs(poses[4]-x)>0.001f || poses[1]!=score || (poses[11]==100f)!=hidden)
            throw new IllegalStateException("Reference Wang game probe failed " + state());
    }

    void advance(long elapsedNanos) {
        fraction += Math.min(1_000_000_000L,Math.max(0,elapsedNanos))*60L;
        ticks = Math.min(8,(int)(fraction/1_000_000_000L));
        fraction %= 1_000_000_000L;
        lastButtons = buttons;
        if (ticks == 0) return; // Do not consume a tap before the first simulation tick.
        if(code!=null){
            PlayerCodeFeed.Offer candidate=code.take();
            if(candidate!=null){
                long epoch=applySignedCode(handle,candidate.wire);
                if(epoch>0)code.accepted(candidate,epoch);
                else GameLogger.w("BlackEngine","Signed WBC candidate rejected");
            }
        }
        int batch = input.consume();
        buttons = batch & 255;
        int held = batch >>> 8;
        if (PlayerConfig.PLAYER_POSITION_HUD) {
            buttons &= 127;
            held &= 127;
        }
        if (ticks > 1 && buttons != held) {
            step(1,buttons);
            step(ticks-1,held);
        } else step(ticks,buttons);
        steps += ticks;
    }

    void pauseTransition() {
        if (handle == 0) return;
        fraction=0;
        step(0,128);
        step(0,0); // Re-arm the project's edge detector for the next transition.
        buttons=lastButtons=0;
        ticks=0;
    }

    void pauseFrame() {
        fraction=0;
        buttons=lastButtons=0;
        ticks=0;
        step(0,0);
    }

    String state() {
        if (PlayerConfig.SPRITES) return "steps=" + steps + " buttons=" + buttons + " x=" + poses[4] +
                " y=" + poses[6] + " tick=" + (int)poses[0] + " score=" + (int)poses[1] +
                " status=" + (int)poses[2] + " level=" + (int)poses[3] + " hp=" + (int)poses[5] +
                " kills=" + (int)poses[8] + " enemies=" + (int)poses[11] + " bullets=" + (int)poses[12];
        return "steps=" + steps + " buttons=" + buttons + " x=" + poses[4] + " z=" + poses[6] +
                " score=" + (int)poses[1] + " targets=" + (int)poses[3] + " hidden=" + (poses[11] == 100f) +
                " camera=" + poses[0];
    }

    void close() {
        if(code!=null){code.closed();code=null;}
        if (PlayerConfig.PARTICLES && emitter != 0) ParticleBatch.destroy(emitter);
        emitter = 0;
        if (handle != 0) destroy(handle);
        handle = 0;
    }
}
