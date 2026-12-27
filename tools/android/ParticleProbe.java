package com.blackengine.player;

import android.util.Log;
import java.nio.ByteBuffer;
import java.nio.ByteOrder;
import java.util.zip.CRC32;

/** Compiled for type checks but stripped from all non-development DEX files. */
final class ParticleProbe extends ParticleBatch {
    private final boolean verifyUpdates;
    private volatile int pending;

    ParticleProbe(boolean verifyUpdates) { this.verifyUpdates = verifyUpdates; }

    void activated(PlayerGame game, int version, boolean retained) {
        if (verifyUpdates) pending = version;
        Log.i("BlackEngine","VFX tuning v"+version+" space="+game.particleSpace+" retained="+retained+
                " tick="+tick(game.emitter)+" hash="+hash(game.emitter)+" "+game.state());
    }

    static void step(PlayerGame game, int frame) {
        game.lastButtons = game.buttons;
        game.buttons = frame == 8 ? PlayerGame.RESET : 0;
        game.ticks = frame == 0 || frame >= 16 ? 0 : frame == 8 ? 1 : 8;
        game.step(game.ticks,game.buttons);
        game.steps += game.ticks;
    }

    private ByteBuffer before, after;
    private static String crc(ByteBuffer image) {
        CRC32 value = new CRC32();
        image.rewind();
        value.update(image);
        String hex = "00000000" + Long.toHexString(value.getValue());
        return hex.substring(hex.length()-8);
    }

    boolean needsHash(int space, long tick, boolean buttonsChanged, int sample, long frame) {
        return sample >= 0 || (pending != 0 && (space == 0 || tick >= 8)) ||
                frame == 24 || frame == 119 || frame % 120 == 0 || buttonsChanged;
    }

    void present(int count, int space, long tick, long hash, boolean buttonsChanged, int width, int height, long device, int sample, long frame) {
        boolean snapshot = sample < 0 && pending != 0 && (space == 0 || tick >= 8);
        if (sample >= 0 || snapshot) {
            long bytes = (long)width*height*4;
            if (bytes <= 0 || bytes > 32L*1024*1024) throw new IllegalStateException("Invalid probe surface");
            if (before == null || before.capacity() != bytes) {
                before = ByteBuffer.allocateDirect((int)bytes).order(ByteOrder.LITTLE_ENDIAN);
                after = ByteBuffer.allocateDirect((int)bytes).order(ByteOrder.LITTLE_ENDIAN);
            }
            before.clear();
            Vulkan.read(device,0,0,width,height,before);
        }
        render(count,space==2,device);
        if (needsHash(space,tick,buttonsChanged,sample,frame)) {
            String msg = "VFX " + (sample >= 0 ? "frame="+sample : snapshot ? "update v"+pending : "live frame="+frame) +
                    " tick="+tick+" active="+count+" canvas="+(space == 2 ? 1 : 0)+" hash="+hash;
            if (sample >= 0 || snapshot) {
                after.clear();
                Vulkan.read(device,0,0,width,height,after);
                int changed = 0;
                for (int i=0;i<before.capacity();i+=4) {
                    if (((before.getInt(i)^after.getInt(i)) & 0xffffff) != 0) ++changed;
                }
                msg += " before="+crc(before)+" after="+crc(after)+" changed="+changed;
                if (sample == 17 || snapshot) before = after = null;
                if (snapshot) pending = 0;
            }
            Log.i("BlackEngine",msg+" size="+width+"x"+height);
        }
    }
}
