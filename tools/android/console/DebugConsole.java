package com.blackengine.player;

import android.content.Context;
import android.view.Gravity;
import android.view.View;
import android.widget.*;
import java.util.ArrayDeque;
import java.util.Locale;

final class DebugConsole extends LinearLayout implements GameLogger.Listener {
    private final ArrayDeque<String> lines=new ArrayDeque<>(256);
    private final TextView text;
    private final ScrollView scroll;
    private final LinearLayout actions;
    private final Button title;
    private boolean queued, open;

    static void attach(FrameLayout layout) {
        DebugConsole console=new DebugConsole(layout.getContext());
        layout.addView(console,new FrameLayout.LayoutParams(-2,-2,Gravity.BOTTOM|Gravity.END));
        GameLogger.listener=console;
    }

    private DebugConsole(Context context) {
        super(context);
        Locale locale=getResources().getConfiguration().getLocales().get(0);
        boolean zh="zh".equals(locale.getLanguage());
        boolean trad="Hant".equals(locale.getScript()) || locale.getCountry().matches("TW|HK|MO");
        String label=zh ? (trad ? "偵錯主控台" : "调试控制台") : "Debug console";
        int dp=Math.round(getResources().getDisplayMetrics().density*8);
        setPadding(dp,dp,dp,dp);
        setOrientation(VERTICAL);
        setBackgroundColor(0xf0101c2b);
        setClickable(true);
        title=button(label);
        addView(title);
        actions=new LinearLayout(context);
        addView(actions,new LayoutParams(-1,-2));
        for (int i=0;i<4;i++) {
            int bit=1<<i;
            Button b=button(GameLogger.LEVELS[i]);
            b.setAlpha((GameLogger.mask&bit)!=0 ? 1f : .45f);
            b.setOnClickListener(v -> {
                GameLogger.mask^=bit;
                v.setAlpha((GameLogger.mask&bit)!=0 ? 1f : .45f);
                refresh();
            });
            actions.addView(b,new LayoutParams(0,-2,1));
        }
        Button clear=button(zh ? (trad ? "清除" : "清空") : "Clear");
        clear.setOnClickListener(v -> { synchronized(this) { lines.clear(); } refresh(); });
        actions.addView(clear,new LayoutParams(0,-2,1));
        text=new TextView(context);
        text.setTextColor(0xffd0e5ff);
        text.setTypeface(android.graphics.Typeface.MONOSPACE);
        text.setTextIsSelectable(true);
        scroll=new ScrollView(context);
        scroll.addView(text);
        addView(scroll,new LayoutParams(-1,0,1));
        scroll.setVisibility(GONE);
        actions.setVisibility(GONE);
        title.setOnClickListener(v -> {
            open=!open;
            title.setText(open ? "×  "+label : label);
            actions.setVisibility(open ? VISIBLE : GONE);
            scroll.setVisibility(open ? VISIBLE : GONE);
            FrameLayout.LayoutParams params=(FrameLayout.LayoutParams)getLayoutParams();
            params.width=open ? -1 : -2;
            params.height=open ? Math.max(dp*20,((View)getParent()).getHeight()*2/3) : -2;
            setLayoutParams(params);
            refresh();
        });
    }

    private Button button(String caption) {
        Button button=new Button(getContext());
        button.setText(caption);
        button.setAllCaps(false);
        button.setTextSize(13);
        button.setPadding(2,2,2,2);
        return button;
    }

    public synchronized void append(int level,String message) {
        if (lines.size()==256) lines.removeFirst();
        lines.addLast(GameLogger.LEVELS[level]+"  "+message);
        if (!queued) { queued=true; postDelayed(this::refresh,100); }
    }

    private synchronized void refresh() {
        queued=false;
        if (!open) return;
        boolean follow=!scroll.canScrollVertically(1);
        StringBuilder out=new StringBuilder();
        for (String line:lines) {
            for (int i=0;i<4;i++) if ((GameLogger.mask&(1<<i))!=0 && line.startsWith(GameLogger.LEVELS[i]))
                out.append(line).append('\n');
        }
        text.setText(out);
        if (follow) scroll.post(() -> scroll.fullScroll(FOCUS_DOWN));
    }

    @Override protected void onDetachedFromWindow() {
        if (GameLogger.listener==this) GameLogger.listener=null;
        super.onDetachedFromWindow();
    }
}
