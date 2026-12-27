package com.blackengine.player;

import java.util.ArrayList;

/** UI events enter per device. Game consumes one snapshot per nonempty fixed-step batch. */
final class PlayerInput {
    // Bits 8..25 are the
    // physical slots in be.gamepad/1 order, never the resulting actions.
    static final int DPAD_LEFT=1<<8, DPAD_RIGHT=1<<9, DPAD_UP=1<<10, DPAD_DOWN=1<<11;
    static final int SOUTH=1<<12, EAST=1<<13, WEST=1<<14, NORTH=1<<15;
    static final int LB=1<<16, RB=1<<17, LT=1<<18, RT=1<<19, LS=1<<20, RS=1<<21;
    private static final int AIM_LEFT=1<<22, AIM_RIGHT=1<<23, AIM_UP=1<<24, AIM_DOWN=1<<25;
    static final int START=1<<26, SELECT=1<<27;

    // Android has distinct key codes for each diagonal. Expand them only
    // when sampling: releasing UP_LEFT must not release a separate UP key.
    static final int DPAD_UP_LEFT=1<<28, DPAD_UP_RIGHT=1<<29, DPAD_DOWN_LEFT=1<<30, DPAD_DOWN_RIGHT=1<<31;
    static int directions(int keys) {
        int result=keys & (DPAD_LEFT|DPAD_RIGHT|DPAD_UP|DPAD_DOWN);
        if ((keys & (DPAD_UP_LEFT|DPAD_DOWN_LEFT))!=0) result |= DPAD_LEFT;
        if ((keys & (DPAD_UP_RIGHT|DPAD_DOWN_RIGHT))!=0) result |= DPAD_RIGHT;
        if ((keys & (DPAD_UP_LEFT|DPAD_UP_RIGHT))!=0) result |= DPAD_UP;
        if ((keys & (DPAD_DOWN_LEFT|DPAD_DOWN_RIGHT))!=0) result |= DPAD_DOWN;
        return result;
    }

    private final class Device {
        final int id;
        int keys, arrows, axes, hat, held, pending;
        long pressed;
        int keyboardMask, keyboardPending;

        // Map only on key transitions. The game owner never scans the key table.
        int updateKeyboard() {
            int previous = 0;
            for (int i=0;i<devices.size();i++) previous |= devices.get(i).keyboardMask;
            long slots = pressed | ((long)(directions(arrows) >>> 8) << 45);
            int mask = 0;
            while (slots != 0) {
                int slot = Long.numberOfTrailingZeros(slots);
                mask |= slot == RESET_SLOT ? 128 : bindings[slot];
                slots &= slots - 1;
            }
            keyboardMask = mask;
            int rising = mask & ~previous;
            keyboardPending |= rising;
            return rising;
        }
        Device(int id) { this.id=id; }

        int update() {
            int mask = 0;
            int slots = ((keys | directions(keys) | axes | hat) & (START-1)) >>> 8;
            while (slots != 0) {
                mask |= map[Integer.numberOfTrailingZeros(slots)];
                slots &= slots-1;
            }
            if ((keys & (START|SELECT)) == (START|SELECT)) mask |= 128;
            int rising = mask & ~held;
            pending |= rising;
            held = mask;
            return rising;
        }
    }
    private final ArrayList<Device> devices = new ArrayList<>();
    private int touch, touchPending;
    private final boolean sprites;
    private final int[] map;
    private final int[] bindings;
    static final int RESET_SLOT=50;
    PlayerInput(boolean sprites, int[] map, int[] keyboard) {
        if (keyboard.length!=RESET_SLOT) throw new IllegalArgumentException("Expected 50 keyboard bindings");
        bindings=keyboard.clone();
        for (int action:bindings)
            if ((action & ~127)!=0) throw new IllegalArgumentException("Invalid keyboard action");
        this.sprites=sprites;
        if (map.length!=18) throw new IllegalArgumentException("Expected 18 gamepad bindings");
        this.map=map.clone();
        for (int action:this.map)
            if ((action & ~127)!=0) throw new IllegalArgumentException("Invalid gamepad action");
    }

    private Device device(int id) {
        for (int i=0;i<devices.size();i++) if (devices.get(i).id==id) return devices.get(i);
        Device next=new Device(id);
        devices.add(next);
        return next;
    }

    synchronized int key(int id, int physical, boolean down) {
        Device d=device(id);
        if (down) d.keys |= physical;
        else d.keys &= ~physical;
        return d.update();
    }

    boolean bound(int slot) {
        return slot==RESET_SLOT || (slot>=0 && slot<bindings.length && bindings[slot]!=0);
    }

    synchronized int keyboard(int id, int slot, boolean down) {
        if (!bound(slot)) return 0;
        Device d=device(id);
        long physical = 1L << slot;
        if (down) d.pressed |= physical;
        else d.pressed &= ~physical;
        return d.updateKeyboard();
    }

    synchronized int keyboardArrow(int id, int physical, boolean down) {
        Device d=device(id);
        if (down) d.arrows |= physical;
        else d.arrows &= ~physical;
        return d.updateKeyboard();
    }

    private static int axis(float value, int previous, int negative, int positive) {
        if (!Float.isFinite(value)) return 0;
        if (value >= .35f || (value > .25f && (previous & positive)!=0)) return positive;
        if (value <= -.35f || (value < -.25f && (previous & negative)!=0)) return negative;
        return 0;
    }

    synchronized int axes(int id, float x, float y, float hatX, float hatY,
                          float aimX, float aimY, float lt, float rt) {
        Device d=device(id);
        d.axes = axis(x,d.axes,DPAD_LEFT,DPAD_RIGHT) | axis(y,d.axes,DPAD_UP,DPAD_DOWN)
               | axis(aimX,d.axes,AIM_LEFT,AIM_RIGHT) | axis(aimY,d.axes,AIM_UP,AIM_DOWN)
               | axis(lt,d.axes,0,LT) | axis(rt,d.axes,0,RT);
        d.hat = axis(hatX,d.hat,DPAD_LEFT,DPAD_RIGHT) | axis(hatY,d.hat,DPAD_UP,DPAD_DOWN);
        return d.update();
    }

    synchronized void pointers(int mask) {
        touchPending |= mask & ~touch;
        touch = mask;
    }
    synchronized void cancelTouch() { touch = touchPending = 0; }
    synchronized void remove(int id) {
        for (int i=0;i<devices.size();i++) if (devices.get(i).id==id) { devices.remove(i); return; }
    }
    synchronized void clear() { devices.clear(); cancelTouch(); }

    // Low byte for tick 1, high byte for the rest. No allocation on the game owner.
    synchronized int consume() {
        int held=touch, pending=touchPending;
        touchPending=0;
        for (int i=0;i<devices.size();i++) {
            Device d=devices.get(i);
            // Reset and upgrade choices fire once, even in a catch-up batch.
            held |= (d.held | d.keyboardMask) & (sprites ? 15 : 127);
            pending |= d.pending | d.keyboardPending;
            d.pending=d.keyboardPending=0;
        }
        return (held<<8) | held | pending;
    }
}
