package com.blackengine.player;

/**
 * Fixed owners for a single SurfaceView. The RHI thread dispatches and submits.
 * At most one simulation can run ahead of presentation. Only the producer writes
 * its slot; the previous slot belongs exclusively to preparation and submission.
 */
final class FramePipeline {
    enum Mode { SOLO, PAIRED, SPLIT }

    static Mode select(int cores, long bytes, boolean powerSave) {
        if (cores >= 6 && bytes >= (6L << 30) && !powerSave) return Mode.SPLIT;
        return cores >= 2 ? Mode.PAIRED : Mode.SOLO;
    }

    /** Both callbacks are bound once at slot allocation, never per draw. */
    abstract static class Frame implements Runnable {
        final Runnable prepareTask = this::prepare;
        abstract void prepare();
    }

    final Mode mode;
    private final Owner game, render;
    private Frame pending;
    private boolean closed;

    FramePipeline(Mode mode) {
        game = mode == Mode.SOLO ? null : startOwner("BE-Game");
        render = game != null && mode == Mode.SPLIT ? startOwner("BE-Render") : null;
        this.mode = game == null ? Mode.SOLO : render == null ? Mode.PAIRED : Mode.SPLIT;
    }

    private static Owner startOwner(String name) {
        // Only a thread-creation failure can merge lanes. Never retry game or
        // rendering work on a different owner after a session has started.
        try { return new Owner(name); }
        catch (OutOfMemoryError | SecurityException unavailable) { return null; }
    }

    // Fence before reading or replacing resources shared with the next tick.
    void awaitGame() {
        if (game != null) game.awaitIdle();
    }

    boolean needsSeed() { return game != null && pending == null; }

    void invalidate() {
        awaitGame();
        pending = null;
    }

    // Commands such as open, level activation and close are never speculative.
    void game(Runnable command) {
        if (closed) throw new IllegalStateException("closed Android frame pipeline");
        if (game == null) command.run();
        else {
            awaitGame();
            game.submit(command);
            game.awaitIdle();
        }
    }

    /**
     * On a generation boundary first capture the current state without ticking.
     * The next tick overlaps CPU preparation and Vulkan submission of that state.
     * A readback requiring the exact tick uses the same owners without overlap.
     */
    Frame produce(Frame next, Frame initial, boolean exact) {
        if (closed) throw new IllegalStateException("closed Android frame pipeline");
        awaitGame();
        Frame ready = pending;
        pending = null;
        if (game == null || exact) {
            game(next);
            ready = next;
        } else {
            if (ready == null) {
                game(initial);
                ready = initial;
            }
            if (ready == next) throw new IllegalStateException("Android frame slot still in use");
            game.submit(next);
            pending = next;
        }
        if (render == null) ready.prepare();
        else {
            render.submit(ready.prepareTask);
            render.awaitIdle();
        }
        return ready;
    }

    void close(Runnable release) {
        if (closed) return;
        try {
            try { invalidate(); }
            finally { game(release); }
        } finally {
            closed = true;
            if (render != null) render.shutdown();
            if (game != null) game.shutdown();
        }
    }

    // One reusable mailbox per physical owner, without per-frame Future,
    // executor queue, spin waits or task allocation. A monitor handoff also
    // publishes native writes made through the frame's direct ByteBuffers.
    private static final class Owner extends Thread {
        private Runnable work;
        private Throwable failure;
        private boolean stopping;

        Owner(String name) {
            super(name);
            start();
        }

        synchronized void submit(Runnable command) {
            if (work != null || failure != null || stopping || command == null)
                throw new IllegalStateException("Invalid dispatch to " + getName());
            work = command;
            notifyAll();
        }

        synchronized void awaitIdle() {
            boolean interrupted = false;
            while (work != null) {
                try { wait(); }
                catch (InterruptedException e) { interrupted = true; }
            }
            if (interrupted) Thread.currentThread().interrupt();
            Throwable error = failure;
            failure = null;
            if (error instanceof Error) throw (Error)error;
            if (error instanceof RuntimeException) throw (RuntimeException)error;
            if (error != null) throw new IllegalStateException(getName(), error);
        }

        @Override public void run() {
            while (true) {
                Runnable command;
                synchronized (this) {
                    while (work == null && !stopping) {
                        try { wait(); }
                        catch (InterruptedException ignored) { /* stop uses the explicit flag */ }
                    }
                    if (stopping) return;
                    command = work;
                }
                Throwable error = null;
                try { command.run(); }
                catch (Throwable cause) { error = cause; }
                synchronized (this) {
                    failure = error;
                    work = null;
                    notifyAll();
                }
            }
        }

        void shutdown() {
            synchronized (this) {
                stopping = true;
                notifyAll();
            }
            boolean interrupted = false;
            while (isAlive()) {
                try { join(); }
                catch (InterruptedException e) { interrupted = true; }
            }
            if (interrupted) Thread.currentThread().interrupt();
        }
    }
}
