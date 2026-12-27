package com.blackengine.player;

/** Checked BE2 table plus a game-owner cursor. Only the Wang AOT function performs transitions. */
final class PlayerBehavior {
    static final int LEGACY = 21, EXTENDED = 120, FIRST = 24;
    static final float MAGIC = -16777216f;
    private static final long SECOND = 1_000_000_000L;
    private static final int[] MIN = {1,0,0,0,0,-30,-1,-10000};
    private static final int[] MAX = {65535,65535,65535,65535,65535,30,16777215,10000};

    interface Step {
        long run(long cursor, long ticks, long event, long after, long next, long primary, long secondary, long speed);
    }

    static int vertexStart(float[] scene) {
        return scene[LEGACY] == MAGIC ? EXTENDED : LEGACY;
    }

    private static int find(float[] scene, int id) {
        for (int i=FIRST; i<EXTENDED && scene[i]!=0; i+=8) {
            if (scene[i]==id) return i;
        }
        return -1;
    }

    private static void check(float value, int min, int max) {
        if (!Float.isFinite(value) || value != (int)value || value < min || value > max) {
            throw new IllegalArgumentException("behavior field");
        }
    }

    static void validate(float[] scene) {
        if (vertexStart(scene) == LEGACY) return;
        if (scene.length < EXTENDED + 33) throw new IllegalArgumentException("behavior without triangles");
        check(scene[22],1,65535);
        check(scene[23],1,65535);
        int last = 0;
        for (int i=FIRST; i<EXTENDED; i+=8) {
            if (scene[i]==0) {
                for (int j=i; j<EXTENDED; ++j) {
                    if (scene[j]!=0) throw new IllegalArgumentException("behavior padding");
                }
                break;
            }
            for (int j=0; j<8; ++j) check(scene[i+j], MIN[j], MAX[j]);
            if (scene[i]<=last) throw new IllegalArgumentException("behavior order");
            if ((scene[i+3]==0) != (scene[i+4]==0)) throw new IllegalArgumentException("behavior deadline");
            last=(int)scene[i];
        }
        if (find(scene,(int)scene[23])<0) throw new IllegalArgumentException("behavior initial");
        for (int i=FIRST; i<EXTENDED && scene[i]!=0; i+=8) {
            for (int j=1; j<=4; ++j) {
                if (j!=3 && scene[i+j]!=0 && find(scene,(int)scene[i+j])<0) {
                    throw new IllegalArgumentException("behavior target");
                }
            }
        }
    }

    private final Step step;
    private float[] scene;
    private int row;
    private long cursor, fraction;

    PlayerBehavior(Step step) { this.step=step; }
    boolean active() { return scene!=null; }
    int id() { return (int)(cursor / 360 / 65536); }
    int age() { return (int)(cursor / 360 % 65536); }
    int phase() { return (int)(cursor % 360); }
    int rgb() { return (int)scene[row+6]; }
    int lift() { return (int)scene[row+7]; }

    // Called after both the table and mesh have passed validation and staging.
    boolean bind(float[] candidate) { return bind(candidate, false); }

    boolean bind(float[] candidate, boolean cold) {
        boolean hasTable=vertexStart(candidate)==EXTENDED;
        boolean retain=!cold && hasTable && active() && scene[22]==candidate[22] && find(candidate,id())>=0;
        scene=hasTable ? candidate : null;
        if (!retain) {
            cursor=hasTable ? (long)candidate[23]*65536*360 : 0;
            fraction=0;
        }
        row=hasTable ? find(candidate,id()) : -1;
        return retain;
    }

    void advance(long deltaNanos) {
        if (!active() || deltaNanos <= 0) return;
        fraction += Math.min(4 * SECOND,deltaNanos)*60;
        int ticks=(int)(fraction/SECOND);
        fraction%=SECOND;
        if (ticks>0) apply(ticks,0);
    }

    void event(int cue) {
        if (active()) apply(0,cue);
    }

    private void apply(int ticks, int cue) {
        do {
            long result=step.run(cursor,ticks,cue,(int)scene[row+3],(int)scene[row+4],
                    (int)scene[row+1],(int)scene[row+2],(int)scene[row+5]);
            int remaining=(int)(result%256);
            cursor=result/256;
            row=find(scene,id());
            if (result<0 || row<0 || (remaining>0 && remaining>=ticks)) {
                throw new IllegalStateException("invalid Wang AOT player_step result");
            }
            ticks=remaining;
        } while (ticks!=0);
    }

    // Probe a real JNI call chain without borrowing or modifying the displayed cursor.
    static void verify(Step step) {
        float[] fixture=new float[EXTENDED+33];
        float[] rows={MAGIC, 9, 1,
                1,2,0,2,2,-3,-1,0,
                2,0,1,3,1,5,-1,0};
        System.arraycopy(rows,0,fixture,21,rows.length);
        validate(fixture);
        PlayerBehavior b=new PlayerBehavior(step);
        b.bind(fixture);
        b.advance(16_666_666);
        b.expect(1,0,0);
        b.advance(1);
        b.expect(1,1,357);
        b.event(1);
        b.expect(2,0,357);
        b.event(2);
        b.expect(1,0,357);
        b.advance(116_666_667); // 7 ticks, crossing 3 deadlines
        b.expect(2,0,0);
        b.event(2);
        b.advance(5*SECOND); // capped at 240 ticks = 48 cycles
        b.expect(1,0,72);

        // A rebind does not retroactively consume an expired deadline.
        float[] longLived=fixture.clone();
        longLived[FIRST+3]=longLived[FIRST+4]=0;
        if (!b.bind(longLived)) throw new IllegalStateException("lost compatible cursor");
        b.advance(50_000_000);
        b.expect(1,3,63);
        b.event(2); // absent target
        b.expect(1,3,63);
        b.bind(fixture);
        b.expect(1,3,63);
        b.advance(16_666_667);
        b.expect(2,0,60);
        long saturated=step.run((65535L * 65536 + 65534) * 360 + 359,2,0,0,0,0,0,1);
        if (saturated != ((65535L * 65536 + 65535) * 360 + 1) * 256) {
            throw new IllegalStateException("Wang AOT behavior saturation");
        }
    }

    private void expect(int state, int age, int phase) {
        if (id()!=state || age()!=age || phase()!=phase) throw new IllegalStateException("Wang AOT behavior vector");
    }
}
