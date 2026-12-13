package com.blackengine.player;

import static com.blackengine.player.PlayerInput.*;

/** No framework stubs, emulator or JNI: exercise the real fixed-step input snapshot. */
public final class PlayerInputTest {
    private static int checks;
    private static int[] keys3d, keys2d;
    private static void check(PlayerInput input, int first, int rest) {
        int batch=input.consume();
        if ((batch & 255)!=first || (batch >>> 8)!=rest)
            throw new AssertionError("check "+checks+": got "+(batch&255)+"/"+(batch>>>8)+" expected "+first+"/"+rest);
        checks++;
    }
    public static void main(String[] args) {
        if (args.length!=118) throw new AssertionError("Expected controller and two keyboard tables");
        int[] values=new int[args.length];
        for (int i=0;i<args.length;i++) values[i]=Integer.parseInt(args[i]);
        int[] defaults=java.util.Arrays.copyOfRange(values,0,18);
        keys3d=java.util.Arrays.copyOfRange(values,18,68);
        keys2d=java.util.Arrays.copyOfRange(values,68,118);
        PlayerInput game=new PlayerInput(false,defaults,keys3d);
        game.key(1,EAST|LT|RT|LS|RS,true);
        game.axes(1,0,0,0,0,1,1,1,1); check(game,0,0);
        game.clear();
        game.axes(1,.349f,-.349f,0,0,0,0,0,0); check(game,0,0);
        game.axes(1,.35f,-.35f,0,0,0,0,0,0); check(game,6,6);
        game.axes(1,.251f,-.251f,0,0,0,0,0,0); check(game,6,6);
        game.axes(1,.25f,-.25f,0,0,0,0,0,0); check(game,0,0);
        game.axes(1,-.35f,.35f,0,0,0,0,0,0); check(game,9,9);
        game.axes(1,-.3f,.3f,1,-1,0,0,0,0); check(game,15,15);
        game.axes(1,-.25f,.25f,0,0,0,0,0,0); check(game,0,0);
        game.key(1,DPAD_LEFT,true);
        game.axes(1,-.3f,0,0,0,0,0,0,0); check(game,1,1);
        game.key(1,DPAD_LEFT,false); check(game,0,0);
        game.axes(1,1,1,0,0,0,0,0,0);
        game.axes(1,0,0,0,0,0,0,0,0); check(game,10,0); check(game,0,0);
        game.axes(1,Float.POSITIVE_INFINITY,Float.NaN,0,0,0,0,0,0); check(game,0,0);

        game.key(1,WEST,true); game.key(1,LB,true);
        game.key(1,WEST,false); check(game,16,16);
        game.key(1,NORTH,true); game.key(1,RB,true);
        game.key(1,RB,false); check(game,48,48);
        game.key(1,SOUTH,true); check(game,112,112);
        game.key(1,START,true); game.key(2,SELECT,true); check(game,112,112);
        game.key(1,SELECT,true); check(game,240,112);
        game.key(1,SELECT,true); check(game,112,112);
        game.key(1,START,false); game.key(1,START,true); check(game,240,112);
        game.clear(); check(game,0,0);

        game.pointers(4); game.keyboard(3,3,true);
        game.key(2,DPAD_RIGHT,true); game.key(2,DPAD_RIGHT,false);
        game.key(2,SOUTH,true); game.key(2,SOUTH,false); check(game,70,6);
        game.key(2,SELECT,true); game.key(2,START,true); game.axes(2,1,1,0,0,0,0,0,0);
        game.remove(2); check(game,6,6);
        game.cancelTouch(); check(game,2,2);
        game.keyboard(3,3,false); game.pointers(8); game.pointers(0);
        game.keyboard(3,49,true); game.keyboard(3,49,false); check(game,72,0);
        game.key(1,START,true); game.key(1,SELECT,true); game.clear(); check(game,0,0);

        PlayerInput sprites=new PlayerInput(true,defaults,keys2d);
        for (int key:new int[]{WEST,LB,NORTH,RB,SOUTH}) {
            int command=(key==WEST || key==LB) ? 16 : key==SOUTH ? 64 : 32;
            sprites.key(1,key,true); check(sprites,command,0);
            sprites.key(1,key,true); check(sprites,0,0);
            sprites.key(1,key,false); check(sprites,0,0);
        }
        directionAliases(defaults);
        customMap();
        keyboardMap(defaults);
        System.out.println("Android input PASS: "+checks+" fixed-step snapshots");
    }

    private static void directionAliases(int[] defaults) {
        PlayerInput game=new PlayerInput(false,defaults,keys3d);
        int[] diagonals={DPAD_UP_LEFT,DPAD_UP_RIGHT,DPAD_DOWN_LEFT,DPAD_DOWN_RIGHT};
        int[] masks={5,6,9,10};
        for (int i=0;i<4;i++) {
            int diagonal=diagonals[i], both=masks[i];
            int vertical=(i<2) ? DPAD_UP : DPAD_DOWN;
            int held=(i<2) ? 4 : 8;
            game.key(1,vertical,true); check(game,held,held);
            game.key(1,diagonal,true); check(game,both,both);
            game.key(1,diagonal,false); check(game,held,held);
            game.key(1,vertical,false); check(game,0,0);
            game.keyboardArrow(1,vertical,true); check(game,held,held);
            game.keyboardArrow(1,diagonal,true); check(game,both,both);
            game.keyboardArrow(1,diagonal,false); check(game,held,held);
            game.keyboardArrow(1,vertical,false); check(game,0,0);
            // Two separate diagonal keys can share a vertical component.
            game.key(1,diagonals[i^1],true);
            game.key(1,diagonal,true); check(game,held|3,held|3);
            game.key(1,diagonals[i^1],false); check(game,both,both);
            game.clear();
        }
        game.key(1,DPAD_LEFT,true);
        game.key(1,DPAD_DOWN_LEFT,true);
        game.key(1,DPAD_LEFT,false); check(game,9,9);
        game.key(1,DPAD_DOWN_LEFT,false); check(game,0,0);
        game.key(1,DPAD_UP,true);
        game.key(1,DPAD_UP_RIGHT,true);
        game.key(1,DPAD_UP_RIGHT,false); check(game,6,4);
        game.remove(1); check(game,0,0);
    }

    private static void keyboardMap(int[] defaults) {
        for (boolean sprites:new boolean[]{false,true}) {
            int[] bindings=sprites ? keys2d : keys3d;
            PlayerInput input=new PlayerInput(sprites,defaults,bindings);
            for (int slot=0;slot<=RESET_SLOT;slot++) {
                int bit=slot==RESET_SLOT ? 128 : bindings[slot];
                int held=bit & (sprites ? 15 : 127);
                if (input.keyboard(1,slot,true)!=bit) throw new AssertionError("missing rising edge");
                check(input,bit,held);
                if (input.keyboard(1,slot,true)!=0) throw new AssertionError("key repeat");
                check(input,held,held);
                input.keyboard(1,slot,false); check(input,0,0);
                input.keyboard(1,slot,true); input.keyboard(1,slot,false);
                check(input,bit,0); check(input,0,0);
            }
            int[] custom=bindings.clone();
            custom[0]=0; custom[9]=1; custom[10]=18; custom[11]=16;
            custom[45]=64; custom[47]=1;
            PlayerInput edited=new PlayerInput(sprites,defaults,custom);
            custom[9]=0;
            edited.keyboard(1,0,true); check(edited,0,0);
            edited.keyboard(1,9,true); check(edited,1,1);
            edited.keyboard(1,10,true); check(edited,19,sprites?3:19);
            edited.keyboard(1,11,true); check(edited,sprites?3:19,sprites?3:19);
            edited.keyboard(1,10,false); check(edited,sprites?1:17,sprites?1:17);
            edited.keyboard(2,11,true); check(edited,sprites?1:17,sprites?1:17);
            edited.remove(1); check(edited,sprites?0:16,sprites?0:16);
            edited.remove(2);
            edited.keyboardArrow(1,DPAD_UP_LEFT,true); check(edited,65,sprites?1:65);
            edited.key(1,DPAD_RIGHT,true); check(edited,sprites?3:67,sprites?3:67);
            edited.keyboardArrow(1,DPAD_UP_LEFT,false); check(edited,2,2);
            edited.keyboard(2,RESET_SLOT,true); edited.remove(2); check(edited,2,2);
            edited.keyboard(1,10,true); edited.clear(); check(edited,0,0);
        }
        for (int bad:new int[]{-1,128}) {
            int[] invalid=keys2d.clone(); invalid[49]=bad;
            try { new PlayerInput(true,defaults,invalid); throw new AssertionError("bad mask"); }
            catch (IllegalArgumentException expected) { }
        }
    }

    private static void customMap() {
        int[] map={2,0,8,10,0,64,16,32,16,32,16,24,4,32,64,16,1,2};
        PlayerInput game=new PlayerInput(false,map,keys3d);
        PlayerInput sprites=new PlayerInput(true,map,keys2d);
        map[0]=0; // compiled bindings are a snapshot
        game.key(1,DPAD_LEFT,true); check(game,2,2);
        game.key(1,DPAD_LEFT,false);
        game.key(1,DPAD_RIGHT|SOUTH,true); check(game,0,0);
        game.keyboardArrow(1,DPAD_DOWN_LEFT,true); check(game,9,9);
        game.keyboard(1,0,true); game.keyboardArrow(1,DPAD_DOWN_LEFT,false); check(game,1,1);
        game.keyboardArrow(1,DPAD_DOWN_LEFT,true); game.keyboard(1,0,false); check(game,9,9);
        game.keyboardArrow(1,DPAD_DOWN_LEFT,false); check(game,0,0);
        game.keyboardArrow(1,DPAD_UP_LEFT,true);
        game.key(1,DPAD_UP_LEFT,true); check(game,15,15);
        game.keyboardArrow(1,DPAD_UP_LEFT,false); check(game,10,10);
        game.key(1,DPAD_UP_LEFT,false); check(game,0,0);
        game.key(1,EAST|LS|RS,true); check(game,100,100);
        game.key(1,EAST|LS|RS,false);
        game.axes(1,-1,0,0,-1,0,0,0,0); check(game,10,10);
        game.axes(1,0,0,0,0,0,0,0,0); check(game,0,0);

        // Each direction and trigger uses physical, not mapped, hysteresis.
        game.axes(1,0,0,0,0,-.34f,.34f,.34f,.34f); check(game,0,0);
        int rising=game.axes(1,0,0,0,0,-.35f,.35f,.35f,0);
        if (rising!=82) throw new AssertionError("aim cue missing");
        check(game,82,82);
        game.axes(1,0,0,0,0,-.30f,.30f,.30f,.30f); check(game,82,82);
        game.axes(1,0,0,0,0,-.25f,.25f,.25f,.25f); check(game,0,0);
        game.axes(1,0,0,0,0,.35f,-.35f,0,.35f); check(game,25,25);
        game.axes(1,0,0,0,0,.3f,-.3f,0,.3f); check(game,25,25);
        game.axes(1,0,0,0,0,Float.NaN,Float.POSITIVE_INFINITY,0,.25f); check(game,0,0);
        game.key(1,RT,true); check(game,24,24);
        game.axes(1,0,0,0,0,0,0,0,.3f);
        game.key(1,RT,false); check(game,0,0);
        game.axes(1,0,0,0,0,0,0,0,1);
        game.key(1,RT,true); game.key(1,RT,false); check(game,24,24);
        game.axes(1,0,0,0,0,0,0,0,0);
        game.axes(1,0,0,0,0,-1,0,0,0);
        game.axes(1,0,0,0,0,0,0,0,0); check(game,64,0); check(game,0,0);

        // Overlapping actions: only newly active bits may generate an edge.
        sprites.key(1,LT,true); check(sprites,16,0);
        sprites.key(1,RT,true); check(sprites,8,8);
        sprites.key(1,LT,false); check(sprites,8,8);
        sprites.axes(1,0,0,0,0,1,0,0,0);
        sprites.key(1,RT,false); check(sprites,0,0);
        sprites.axes(1,0,0,0,0,0,0,0,0);
        sprites.key(1,RT,true); sprites.key(1,RT,false);
        check(sprites,24,0); check(sprites,0,0);
        sprites.key(1,START,true); sprites.key(2,SELECT,true); check(sprites,0,0);
        sprites.key(1,SELECT,true); check(sprites,128,0); check(sprites,0,0);
        sprites.keyboard(3,0,true); sprites.pointers(4);
        sprites.axes(1,0,0,0,0,-1,1,1,1);
        sprites.remove(1); check(sprites,5,5);
        sprites.axes(2,0,0,0,0,-1,1,1,1);
        sprites.clear(); check(sprites,0,0);
    }
}
