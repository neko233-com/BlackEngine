package com.blackengine.player;

import android.content.Context;
import android.graphics.drawable.GradientDrawable;
import android.util.Log;
import android.util.TypedValue;
import android.view.Gravity;
import android.widget.Button;
import android.widget.FrameLayout;
import java.util.concurrent.atomic.AtomicBoolean;

/** Only compiled into the offline A/B preview APK. */
final class CodePreview {
    private static native int switchGame(long token, int width, int height, float[] poses);

    private final Button button;
    private final GradientDrawable pill = new GradientDrawable();
    private final AtomicBoolean requested = new AtomicBoolean();
    private boolean busy;             // UI thread: consume taps until the result is visible.
    private boolean usingB;           // game owner: follows the live Wang session across native window changes.

    CodePreview(Context context, FrameLayout layout) {
        button = new Button(context);
        button.setAllCaps(false);
        button.setPadding(0,0,0,0);
        button.setGravity(Gravity.CENTER);
        button.setBackground(pill);
        button.setTextColor(0xffedf3ff);
        button.setSingleLine();
        showResult(false,false);
        button.setOnClickListener(v -> {
            if (busy) return;
            busy = true;
            button.setAlpha(0.65f);
            requested.set(true);
        });

        // Match PlayerControls' coordinate space. Only the pill is a touch target:
        // another finger can keep dragging the stick while this one switches code.
        layout.setMotionEventSplittingEnabled(true);
        layout.addView(button,new FrameLayout.LayoutParams(0,0,Gravity.TOP | Gravity.CENTER_HORIZONTAL));
        layout.addOnLayoutChangeListener((v,l,t,r,b,oldL,oldT,oldR,oldB) -> {
            if (r-l == oldR-oldL && b-t == oldB-oldT) return;
            float unit = Math.min(r-l,b-t)/420f;
            FrameLayout.LayoutParams params = (FrameLayout.LayoutParams)button.getLayoutParams();
            params.width = Math.round(132*unit);
            params.height = Math.round(46*unit);
            // Leave the sprite template's central clock and health strip visible.
            params.topMargin = Math.round((PlayerConfig.SPRITES ? 56 : 10)*unit);
            button.setLayoutParams(params);
            button.setTextSize(TypedValue.COMPLEX_UNIT_PX,14*unit);
            pill.setCornerRadius(23*unit);
        });
    }

    private void showResult(boolean activeB, boolean rejected) {
        String current = activeB ? "B" : "A";
        String target = activeB ? "A" : "B";
        pill.setColor(rejected ? 0xff8a303a : activeB ? 0xff55439a : 0xff126259);
        button.setText(current + (rejected ? " · Failed → " : " · Switch to ") + target);
        button.setContentDescription("Active " + current +
                (rejected ? ". Switch rejected. Retry " : ". Switch to ") + target);
        button.setAlpha(1f);
        busy = false;
    }

    // Before input/advance on the game owner, never during a sample or draw.
    void apply(PlayerGame game, long token, int width, int height) {
        if (!requested.get() || token == 0 || width <= 0 || height <= 0) return;
        requested.set(false);
        String from = usingB ? "B" : "A";
        int result = switchGame(token,width,height,game.poses);
        boolean rejected = result != 0 && result != 1;
        if (!rejected) usingB = result == 1;
        boolean activeB = usingB;
        Log.i("BlackEngine","BECompare " + (rejected ? "rejected" : "accepted") +
                " from=" + from + " active=" + (activeB ? "B" : "A") + " " + game.state());
        button.post(() -> showResult(activeB,rejected));
    }
}
