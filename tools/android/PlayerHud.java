package com.blackengine.player;

import android.content.Context;
import android.graphics.Canvas;
import android.graphics.Paint;
import android.graphics.Rect;
import android.view.MotionEvent;
import android.view.View;
import java.nio.charset.StandardCharsets;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.Calendar;
import java.util.Locale;
import java.util.concurrent.atomic.AtomicLong;

/** The logic lane publishes immutable commands; only the UI thread touches Canvas. */
final class PlayerHud extends View {
    private final Paint paint = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final AtomicLong click = new AtomicLong();
    private final ArrayList<Rect> hits = new ArrayList<>();
    private final long locale;
    final long date;
    private volatile byte[] latest;
    private byte[] painted;
    private int frameWidth, frameHeight;
    private volatile int requestedWidth, requestedHeight;

    PlayerHud(Context context) {
        super(context);
        Locale l=Locale.getDefault();
        locale=!"zh".equals(l.getLanguage()) ? 0 :
            ("Hant".equals(l.getScript()) || "TW".equals(l.getCountry()) || "HK".equals(l.getCountry()) || "MO".equals(l.getCountry()) ? 2 : 1);
        Calendar t=Calendar.getInstance();
        date=t.get(Calendar.YEAR)*100000000L+(1+t.get(Calendar.MONTH))*1000000L+
            t.get(Calendar.DAY_OF_MONTH)*10000L+t.get(Calendar.HOUR_OF_DAY)*100L+t.get(Calendar.MINUTE);
        paint.setStrokeWidth(2);paint.setTextSize(16);
    }
    long packet(int w,int h) {
        if(w<=0 || h<=0 || w>16383 || h>16383) return 0;
        requestedWidth=w;requestedHeight=h;
        return ((locale*16384+w)*16384+h)*268435456L+click.getAndSet(0);
    }
    void publish(byte[] frame) {
        if(Arrays.equals(frame,latest)) return;
        latest=frame;postInvalidateOnAnimation();
    }
    @Override public boolean onTouchEvent(MotionEvent event) {
        if(event.getActionMasked()!=MotionEvent.ACTION_DOWN) return true;
        int x=(int)(event.getX()*frameWidth/Math.max(1,getWidth()));
        int y=(int)(event.getY()*frameHeight/Math.max(1,getHeight()));
        for(Rect r:hits) if(r.contains(x,y)){click.set((x+1L)*16384+y+1);return true;}
        return false;
    }
    @Override protected void onDraw(Canvas c) {
        painted=latest;hits.clear();
        frameWidth=requestedWidth;frameHeight=requestedHeight;
        if(painted==null || frameWidth<=0 || frameHeight<=0) return;
        c.save();c.scale((float)getWidth()/frameWidth,(float)getHeight()/frameHeight);
        for(String row:new String(painted,StandardCharsets.UTF_8).split("\n")){
            String[] p=row.split("\t",7);if(p.length!=7) continue;
            try {
                int x=Integer.parseInt(p[1]),y=Integer.parseInt(p[2]),a=Integer.parseInt(p[3]),b=Integer.parseInt(p[4]);
                paint.setColor(0xff000000|Integer.parseInt(p[5]));
                switch(p[0]){
                    case "H": hits.add(new Rect(x,y,x+a,y+b));break;
                    case "L": c.drawLine(x,y,a,b,paint);break;
                    case "Q": c.drawRect(x,y,x+a,y+b,paint);break;
                    case "T": c.save();c.clipRect(x,y,x+a,y+24);c.drawText(p[6],x,y+17,paint);c.restore();break;
                }
            } catch(NumberFormatException ignored) {}
        }
        c.restore();
    }
}
