package com.blackengine.player;

import android.content.Context;
import android.graphics.Canvas;
import android.graphics.Paint;
import android.graphics.Typeface;
import android.view.MotionEvent;
import android.view.View;
import java.util.Locale;
import java.util.function.IntConsumer;

/** Native multi-pointer overlay: left virtual stick plus simultaneous actions on the right. */
final class PlayerControls extends View {
    private static final float HUD_BOTTOM = 50f;
    private final PlayerGame game;
    private final IntConsumer cue;
    private final Runnable pauseToggle;
    private final Paint paint = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final int[] actions = new int[32]; // Android pointer IDs, not transient event indices
    private float unit, centerX, centerY, stickX, stickY, dx, dy;
    private int stick=-1, mask;
    private volatile int score=-1, total, spriteStatus;
    private volatile float flash;
    private volatile float playerX, playerY, playerZ;
    private volatile boolean gameplayPaused;
    private String label="";
    private int shownScore=-1, shownTotal=-1;
    private final boolean traditional, chinese;

    PlayerControls(Context context, PlayerGame game, IntConsumer cue, Runnable pauseToggle) {
        super(context);
        this.game = game;
        this.cue = cue;
        this.pauseToggle = pauseToggle;
        Locale locale=Locale.getDefault();
        chinese="zh".equalsIgnoreCase(locale.getLanguage());
        traditional=chinese && ("TW".equalsIgnoreCase(locale.getCountry()) || "HK".equalsIgnoreCase(locale.getCountry()) ||
                "MO".equalsIgnoreCase(locale.getCountry()) || "Hant".equalsIgnoreCase(locale.getScript()));
        if (PlayerConfig.SPRITES) {
            // Input surface only. All visible UI is emitted by the Wang sprite batch.
            setWillNotDraw(true);
            setContentDescription("拖动移动，升级时点按选项，右上重置");
            return;
        }
        paint.setTypeface(Typeface.create("sans-serif-medium",Typeface.NORMAL));
        paint.setTextAlign(Paint.Align.CENTER);
        setContentDescription(PlayerConfig.PLAYER_POSITION_HUD
                ? (traditional ? "左側拖動移動，右上角暫停" : chinese ? "左侧拖动移动，右上角暂停" : "Drag left to move, pause at top right")
                : (traditional ? "左側拖動移動，右側拾取，左右箭頭旋轉視角，右上重置" : chinese ? "左侧拖动移动，右侧拾取，左右箭头旋转视角，右上重置" : "Drag left to move, pick up on the right, turn with arrows, reset at top right"));
    }

    @Override protected void onSizeChanged(int w, int h, int oldW, int oldH) {
        unit = Math.min(w,h)/420f;
        centerX=74*unit;
        centerY=h-76*unit;
        release();
    }

    void update(float[] poses) {
        if (PlayerConfig.PLAYER_POSITION_HUD) {
            playerX=poses[1];
            playerY=poses[2];
            playerZ=poses[3];
            postInvalidateOnAnimation();
            return;
        }
        if (PlayerConfig.SPRITES) {
            spriteStatus = (int)poses[2];
            return;
        }
        int next = (int)poses[1], count = (int)poses[3];
        if (score != next || count != total || poses[2] != flash) {
            score = next;
            total = count;
            flash = poses[2];
            postInvalidateOnAnimation();
        }
    }

    void setGameplayPaused(boolean paused) {
        gameplayPaused=paused;
        postInvalidateOnAnimation();
    }

    int subtitleTopInset() {
        return PlayerConfig.SPRITES ? 0 : (int)Math.ceil(HUD_BOTTOM * unit);
    }

    void release() {
        java.util.Arrays.fill(actions,0);
        stick=-1;
        mask=0;
        dx=dy=0;
        game.input.cancelTouch();
        invalidate();
    }

    private int action(float x, float y) {
        float right = (getWidth()-x)/unit;
        float bottom = (getHeight()-y)/unit;
        if (right <= 90 && y <= 60*unit) return PlayerGame.RESET;
        if (PlayerConfig.SPRITES) {
            if (spriteStatus != 1) return 0; // Drag from either side.
            return PlayerGame.CCW << Math.min(2, Math.max(0, (int)(3*x/getWidth())));
        }
        if (bottom<=70 && right>=104 && right<206) return right>=155 ? PlayerGame.CCW : PlayerGame.CW;
        return PlayerGame.PICKUP;
    }

    @Override public boolean onTouchEvent(MotionEvent event) {
        int type=event.getActionMasked(), index=event.getActionIndex(), id=event.getPointerId(index);
        if (type==MotionEvent.ACTION_CANCEL) { release(); return true; }
        if (PlayerConfig.PLAYER_POSITION_HUD && gameplayPaused) {
            if (type==MotionEvent.ACTION_DOWN) pauseToggle.run();
            return true;
        }
        if (type==MotionEvent.ACTION_DOWN || type==MotionEvent.ACTION_POINTER_DOWN) {
            float x=event.getX(index), y=event.getY(index);
            if (PlayerConfig.PLAYER_POSITION_HUD && (getWidth()-x)/unit<=94 && y<=60*unit) {
                pauseToggle.run();
                return true;
            }
            int selected = PlayerConfig.SPRITES || x>=getWidth()/2f ? action(x,y) : 0;
            if (selected == 0) {
                if (stick<0) { stick=id; stickX=x; stickY=y; dx=dy=0; }
            } else {
                actions[id]=selected;
                if (actions[id]==PlayerGame.PICKUP) cue.accept(1);
                if (actions[id]==PlayerGame.RESET) cue.accept(2);
            }
        }
        if (stick>=0) {
            int i=event.findPointerIndex(stick);
            if (i>=0) {
                dx=event.getX(i)-stickX;
                dy=event.getY(i)-stickY;
                float threshold=9*unit;
                actions[stick]=(dx>threshold ? PlayerGame.RIGHT : dx<-threshold ? PlayerGame.LEFT : 0) |
                        (dy>threshold ? PlayerGame.BACK : dy<-threshold ? PlayerGame.FORWARD : 0);
            }
        }
        if (type==MotionEvent.ACTION_UP || type==MotionEvent.ACTION_POINTER_UP) {
            // A rapid drag may only have a final coordinate on release.
            if (stick==id) { game.pointers(mask | actions[id]); stick=-1; dx=dy=0; }
            actions[id]=0;
        }
        mask=0;
        for (int value:actions) mask |= value;
        game.pointers(mask);
        invalidate();
        return true;
    }

    private void circle(Canvas canvas,float x,float y,float radius,int color) {
        paint.setColor(color);
        canvas.drawCircle(x,y,radius,paint);
    }

    private void button(Canvas canvas,float x,float y,float radius,int bit,String text) {
        circle(canvas,x,y,radius,(mask&bit)!=0 ? 0xff7764ed : 0xcc141a30);
        paint.setColor(0x998f9ec0);
        paint.setStrokeWidth(1);
        paint.setStyle(Paint.Style.STROKE);
        canvas.drawCircle(x,y,radius,paint);
        paint.setStyle(Paint.Style.FILL);
        paint.setColor(0xffffffff);
        paint.setTextSize(radius>=30 ? 14 : 17);
        canvas.drawText(text,x,y+5,paint);
    }

    @Override protected void onDraw(Canvas canvas) {
        if (PlayerConfig.SPRITES || unit<=0) return;
        canvas.save();
        canvas.scale(unit,unit);
        float w=getWidth()/unit, h=getHeight()/unit;
        paint.setColor(0xdd131a30);
        canvas.drawRoundRect(16,16,134,HUD_BOTTOM,17,17,paint);
        canvas.drawRoundRect(w-83,16,w-16,HUD_BOTTOM,17,17,paint);
        if (PlayerConfig.PLAYER_POSITION_HUD) {
            paint.setColor(0xffedf3ff);
            paint.setTextSize(13);
            canvas.drawText(String.format(Locale.ROOT,"X %.2f   Y %.2f   Z %.2f",playerX,playerY,playerZ),75,38,paint);
            paint.setTextSize(12);
            canvas.drawText(gameplayPaused
                    ? traditional ? "繼續" : chinese ? "继续" : "Resume"
                    : traditional ? "暫停" : chinese ? "暂停" : "Pause",w-49.5f,37,paint);
            if (gameplayPaused) {
                canvas.drawColor(0xb8000713);
                float left=w*0.2f, top=h*0.37f, right=w*0.8f, bottom=h*0.63f;
                paint.setColor(0xff111d35);
                canvas.drawRoundRect(left,top,right,bottom,22,22,paint);
                paint.setColor(0xffedf3ff);
                paint.setTextSize(26);
                canvas.drawText(traditional ? "已暫停" : chinese ? "已暂停" : "Paused",w/2,h*0.46f,paint);
                paint.setTextSize(15);
                canvas.drawText(traditional ? "點選此處繼續" : chinese ? "点按此处继续" : "Tap to resume",w/2,h*0.55f,paint);
                canvas.restore();
                return;
            }
            float x=stick<0 ? centerX/unit : stickX/unit;
            float y=stick<0 ? centerY/unit : stickY/unit;
            circle(canvas,x,y,48,0x78111729);
            circle(canvas,x,y,44,0x252f4269);
            float length=(float)Math.hypot(dx,dy);
            float scale=length>0 ? Math.min(1/unit,27/length) : 0;
            circle(canvas,x+dx*scale,y+dy*scale,20,stick<0 ? 0xbba3b1cc : 0xffc6cffa);
            canvas.restore();
            return;
        }
        int current=score, count=total;
        if (shownScore!=current || shownTotal!=count) {
            label=current+" / "+count;
            shownScore=current;
            shownTotal=count;
        }
        float x=stick<0 ? centerX/unit : stickX/unit;
        float y=stick<0 ? centerY/unit : stickY/unit;
        circle(canvas,37,33,6+Math.min(1f,Math.max(0,flash))*4,0xff70f1db);
        paint.setColor(0xffedf3ff);
        paint.setTextSize(15);
        canvas.drawText(label,85,38,paint);
        paint.setTextSize(12);
        canvas.drawText("重置",w-49.5f,37,paint);
        circle(canvas,x,y,48,0x78111729);
        circle(canvas,x,y,44,0x252f4269);
        float length=(float)Math.hypot(dx,dy);
        float scale=length>0 ? Math.min(1/unit,27/length) : 0;
        circle(canvas,x+dx*scale,y+dy*scale,20,stick<0 ? 0xbba3b1cc : 0xffc6cffa);
        button(canvas,w-62,h-65,37,PlayerGame.PICKUP,"拾取");
        button(canvas,w-180,h-43,21,PlayerGame.CCW,"‹");
        button(canvas,w-130,h-43,21,PlayerGame.CW,"›");
        canvas.restore();
    }
}
