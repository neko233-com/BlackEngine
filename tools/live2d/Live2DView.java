package com.blackengine.player;

import android.content.res.AssetManager;
import java.io.ByteArrayOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.nio.ByteBuffer;
import java.nio.ByteOrder;

// Owned by the game thread. Each SceneFrame carries its own snapshot, so a
// pipelined draw always sees the same game tick as the regular scene geometry.
final class Live2DView {
    private static native int evaluate(long game,byte[] setup,int ticks,ByteBuffer output);
    static native void submit(long device,ByteBuffer packet,int count);
    static ByteBuffer buffer(){return ByteBuffer.allocateDirect(32768*4).order(ByteOrder.nativeOrder());}
    private final ByteBuffer values=buffer();
    private final byte[] setup;
    private boolean initialized;
    private int count;
    private int light;
    int indirect(PlayerGame game){return count>0 && values.getFloat(0)==-10 ? light : game.light();}
    Live2DView(AssetManager assets){
        try(InputStream in=assets.open("live2d.json");ByteArrayOutputStream out=new ByteArrayOutputStream()){
            byte[] block=new byte[16384];
            for(int n;(n=in.read(block))!=-1;){if(out.size()+n>33554432)throw new IOException("Live2D index too large");out.write(block,0,n);}
            setup=out.toByteArray();
        }catch(IOException e){throw new IllegalStateException("Missing Live2D scene",e);}
    }
    void step(long handle,int ticks){
        values.clear();
        count=evaluate(handle,initialized?null:setup,ticks,values);
        if(count<2||count>32768)throw new IllegalStateException("Invalid Live2D scene frame");
        if(values.getFloat(0)==-10)light=(int)values.getFloat(--count*4);
        initialized=true;
    }
    int snapshot(ByteBuffer dest){
        values.position(0).limit(count*4);dest.clear();dest.put(values);dest.flip();
        return count;
    }
}
