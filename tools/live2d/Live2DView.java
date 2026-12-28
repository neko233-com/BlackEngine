package com.blackengine.player;

import android.content.Context;
import android.content.res.AssetManager;
import android.graphics.PixelFormat;
import android.opengl.GLSurfaceView;
import java.io.ByteArrayOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.nio.ByteBuffer;
import java.nio.ByteOrder;
import javax.microedition.khronos.egl.EGLConfig;
import javax.microedition.khronos.opengles.GL10;

// A transparent native layer below the Android controls. Only the owner of
// the Wang session calls step. EGL sees a complete snapshot, never the VM.
final class Live2DView extends GLSurfaceView implements GLSurfaceView.Renderer {
    private static native long open(AssetManager assets);
    private static native int evaluate(long game, byte[] setup, int ticks, ByteBuffer output);
    private static native boolean draw(long actor,int w,int h,ByteBuffer values,int count);
    private static native void close(long actor,boolean current);
    private long actor;
    private final ByteBuffer pending=ByteBuffer.allocateDirect(8192*4).order(ByteOrder.nativeOrder());
    private final ByteBuffer current=ByteBuffer.allocateDirect(8192*4).order(ByteOrder.nativeOrder());
    private final ByteBuffer frame=ByteBuffer.allocateDirect(8192*4).order(ByteOrder.nativeOrder());
    private byte[] setup;
    private int width,height,used;
    private long previous;

    Live2DView(Context context){
        super(context);
        try(InputStream in=context.getAssets().open("live2d.json");ByteArrayOutputStream out=new ByteArrayOutputStream()){
            byte[] block=new byte[16384];
            for(int n;(n=in.read(block))!=-1;){if(out.size()+n>8388608)throw new IOException("Live2D setup too large");out.write(block,0,n);}
            setup=out.toByteArray();
        }catch(IOException e){throw new IllegalStateException("Missing Live2D asset manifest",e);}
        setClickable(false);
        setFocusable(false);
        setZOrderMediaOverlay(true);
        setEGLContextClientVersion(3);
        setEGLConfigChooser(8,8,8,8,0,0);
        getHolder().setFormat(PixelFormat.TRANSLUCENT);
        setRenderer(this);
        setRenderMode(RENDERMODE_WHEN_DIRTY);
    }

    void resetSession(){previous=0;}
    void step(long handle,int ticks){
        int count=evaluate(handle,previous==handle?null:setup,ticks,pending);
        if(count<6||count>8192)throw new IllegalStateException("Invalid Live2D game packet");
        previous=handle;
        synchronized(current){
            pending.position(0).limit(count*4);
            current.clear();current.put(pending);current.flip();
            used=count;
        }
        requestRender();
    }
    @Override public void onSurfaceCreated(GL10 unused,EGLConfig config){
        if(actor!=0) close(actor,false);
        actor=open(getContext().getAssets());
        if(actor==0)throw new IllegalStateException("Cannot create Live2D GLES3 layer");
        android.util.Log.i("BlackEngine","Live2D native GLES3 ready");
    }
    @Override public void onSurfaceChanged(GL10 unused,int w,int h){width=w;height=h;}
    @Override public void onDrawFrame(GL10 unused){
        int length;
        synchronized(current){
            length=used;
            if(length>0){frame.clear();current.rewind();frame.put(current);frame.flip();}
        }
        if(length==0){
            android.opengl.GLES30.glClearColor(0,0,0,0);
            android.opengl.GLES30.glClear(android.opengl.GLES30.GL_COLOR_BUFFER_BIT);return;
        }
        if(width>0&&height>0&&!draw(actor,width,height,frame,length))throw new IllegalStateException("Live2D draw failed");
    }
    @Override protected void onDetachedFromWindow(){
        // GLSurfaceView joins the EGL thread and destroys the old context.
        super.onDetachedFromWindow();
        if(actor!=0){close(actor,false);actor=0;}
    }
}
