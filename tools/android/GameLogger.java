package com.blackengine.player;

import android.util.Log;
import java.nio.charset.StandardCharsets;

// Logcat and the optional on-screen view share the same switches. Never send
// free-form game text to the private, event-only PlayerLog file.
final class GameLogger {
    static final String[] LEVELS = {"debug","info","warn","error"};
    static volatile int mask = PlayerConfig.LOG_MASK;
    interface Listener { void append(int level, String message); }
    static volatile Listener listener;

    static void i(String tag,String text) { write(1,tag,text,null); }
    static void w(String tag,String text) { write(2,tag,text,null); }
    static void w(String tag,String text,Throwable cause) { write(2,tag,text,cause); }

    private static void write(int level,String tag,String message,Throwable cause) {
        if ((mask & (1<<level)) == 0) return;
        Log.println(Log.DEBUG+level,tag,cause==null ? message : message+"\n"+Log.getStackTraceString(cause));
        Listener target=listener;
        if (target!=null) target.append(level,message.length()>2048 ? message.substring(0,2048) : message);
    }

    static void receive(byte[] bytes) {
        if (bytes==null) return;
        for (String line:new String(bytes,StandardCharsets.UTF_8).split("\n")) {
            for (int i=0;i<LEVELS.length;i++) {
                String prefix="[BE:"+LEVELS[i]+"] ";
                if (line.startsWith(prefix)) { write(i,"BlackEngine",line.substring(prefix.length()),null); break; }
            }
        }
    }
}
