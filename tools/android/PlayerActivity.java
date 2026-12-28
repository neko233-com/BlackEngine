package com.blackengine.player;

import android.app.Activity;
import android.view.Surface;
import android.view.SurfaceView;
import android.os.Bundle;
import android.hardware.input.InputManager;
import android.view.InputDevice;
import android.view.KeyEvent;
import android.view.MotionEvent;
import android.view.View;
import android.view.WindowManager;
import java.io.IOException;
import java.nio.ByteBuffer;
import java.nio.ByteOrder;

/** Android lifecycle and Vulkan presentation. Wang owns the game session. */
public final class PlayerActivity extends Activity implements Vulkan.Renderer, InputManager.InputDeviceListener {
    private InputManager inputs;
    private boolean acceptingInput;
    static { System.loadLibrary("wang_embed"); System.loadLibrary("blackengine"); }
    private Vulkan rhi;
    private long device;
    private String renderer;
    final String rendererName() { return renderer; }
    private PlayerGame game;
    private PlayerHud hud;
    private PlayerPresentation presentation;
    private PlayerCodeFeed signedCode;
    private android.widget.TextView subtitle;
    private PlayerBehavior behavior;
    private FramePipeline pipeline;
    private SceneFrame nextFrame, otherFrame;
    private volatile boolean destroyed;
    private final Runnable releaseGame = () -> {
        if (presentation != null) presentation.closeRuntime();
        if (game != null) game.close();
    };
    // No retained ParticleBatch field descriptor: inactive APKs omit that class.
    private Object particles;
    private int particleSample = -1;
    private PlayerControls controls;
    private boolean referenceGame;
    private int lastVersion = -1, lastStatus = -1;
    private float[] liveMesh;
    private UpdateManifest.Texture liveTexture;
    private static final String TAG = "BlackEngine";
    private final PlayerUpdate updates = new PlayerUpdate();
    private SurfaceView view;
    private boolean paused;
    private int width, height, surfaceWidth, surfaceHeight, vertexCount, meshId, activeVersion, rejectedVersion;
    private int textureId, textureVersion, rejectedTextureVersion;
    private int bundleColor = -1;
    private BundleStore.Release failedUpload;
    private float ambient;
    private long frame, last, elapsed, started, cpuTotal, workerCpu;
    final long workerCpuNanos() { return workerCpu; }
    private ByteBuffer probe;
    private volatile PlayerAudio audio;
    private UpdateManifest.Bank baseBank, bank;

    @Override protected void onCreate(Bundle saved) {
        super.onCreate(saved);
        game = PlayerConfig.GAME ? new PlayerGame(getAssets()) : null;
        if (game == null) throw new IllegalStateException("Android requires a Wang session");
        presentation = PlayerPresentation.load(this, text -> runOnUiThread(() -> showSubtitle(text)));
        signedCode = PlayerCodeFeed.load(this);
        behavior = new PlayerBehavior(game::behaviorStep);
        PlayerLog.start(this);
        if (PlayerConfig.deviceProbe(this)) {
            probe = ByteBuffer.allocateDirect(256 * 256 * 4);
        }
        baseBank = bank = PlayerUpdate.bundledAudio(this);
        referenceGame = PlayerConfig.DEVELOPMENT && probe != null && getIntent().getBooleanExtra("beGameProbe", false);
        if (PlayerConfig.PARTICLES && PlayerConfig.DEVELOPMENT && probe != null && getIntent().getBooleanExtra("beParticles", false))
            particleSample = 0;
        android.app.ActivityManager manager = (android.app.ActivityManager)getSystemService(ACTIVITY_SERVICE);
        android.app.ActivityManager.MemoryInfo memory = new android.app.ActivityManager.MemoryInfo();
        if (manager != null) manager.getMemoryInfo(memory);
        android.os.PowerManager power = (android.os.PowerManager)getSystemService(POWER_SERVICE);
        int cores = Runtime.getRuntime().availableProcessors();
        boolean lowPower = power == null || power.isPowerSaveMode() ||
                (android.os.Build.VERSION.SDK_INT >= 29 &&
                 power.getCurrentThermalStatus() >= android.os.PowerManager.THERMAL_STATUS_SEVERE);
        pipeline = new FramePipeline(FramePipeline.select(cores, memory.totalMem, lowPower));
        nextFrame = new SceneFrame();
        otherFrame = pipeline.mode == FramePipeline.Mode.SOLO ? nextFrame : new SceneFrame();
        GameLogger.i(TAG, "Android frames=" + pipeline.mode + " cores=" + cores + " memory=" + memory.totalMem +
                " powerSave=" + lowPower + " RHI=BE-RHI Vulkan");
        view = new SurfaceView(this);
        view.getHolder().setFormat(android.graphics.PixelFormat.RGBA_8888);
        rhi = new Vulkan(view,this,probe != null);
        if (game != null) {
            inputs = (InputManager)getSystemService(INPUT_SERVICE);
            controls = new PlayerControls(this, game, cue -> action(cue, false), this::toggleGameplayPause);
            android.widget.FrameLayout layout = new android.widget.FrameLayout(this);
            layout.addView(view);
            layout.addView(controls);
            if(!PlayerConfig.SPRITES){hud=new PlayerHud(this);layout.addView(hud);}
            if (presentation != null) {
                subtitle = new android.widget.TextView(this);
                subtitle.setTextColor(android.graphics.Color.WHITE);
                subtitle.setBackgroundColor(0xc0000000);
                subtitle.setTextSize(17);
                subtitle.setGravity(android.view.Gravity.CENTER);
                int margin = Math.round(12 * getResources().getDisplayMetrics().density);
                subtitle.setPadding(margin, margin/2, margin, margin/2);
                subtitle.setVisibility(View.GONE);
                android.widget.FrameLayout.LayoutParams pos = new android.widget.FrameLayout.LayoutParams(
                        -2,-2,android.view.Gravity.TOP | android.view.Gravity.CENTER_HORIZONTAL);
                pos.setMargins(margin,margin,margin,margin);
                layout.addView(subtitle,pos);
                controls.addOnLayoutChangeListener((child,l,t,r,b,oldL,oldT,oldR,oldB) ->
                        subtitle.setTranslationY(controls.subtitleTopInset()));
            }
            PlayerConfig.attachConsole(layout);
            setContentView(layout);
        } else {
            view.setOnClickListener(v -> action(1, true));
            view.setOnLongClickListener(v -> { action(2, false); return true; });
            setContentView(view);
        }
        getWindow().addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
    }

    private void showSubtitle(String text) {
        if (destroyed || subtitle == null) return;
        subtitle.setText(text);
        subtitle.setVisibility(text.isEmpty() ? View.GONE : View.VISIBLE);
    }

    private static int keyboardSlot(int key) {
        if (key==KeyEvent.KEYCODE_R) return PlayerInput.RESET_SLOT;
        if (key>=KeyEvent.KEYCODE_A && key<=KeyEvent.KEYCODE_Z)
            return key-KeyEvent.KEYCODE_A-(key>KeyEvent.KEYCODE_R ? 1 : 0);
        if (key>=KeyEvent.KEYCODE_0 && key<=KeyEvent.KEYCODE_9) return 25+key-KeyEvent.KEYCODE_0;
        if (key>=KeyEvent.KEYCODE_NUMPAD_0 && key<=KeyEvent.KEYCODE_NUMPAD_9) return 35+key-KeyEvent.KEYCODE_NUMPAD_0;
        return key==KeyEvent.KEYCODE_SPACE ? 49 : -1;
    }

    private static int gameKey(int key) {
        switch (key) {
            case KeyEvent.KEYCODE_DPAD_LEFT: return PlayerInput.DPAD_LEFT;
            case KeyEvent.KEYCODE_DPAD_RIGHT: return PlayerInput.DPAD_RIGHT;
            case KeyEvent.KEYCODE_DPAD_UP: return PlayerInput.DPAD_UP;
            case KeyEvent.KEYCODE_DPAD_DOWN: return PlayerInput.DPAD_DOWN;
            case KeyEvent.KEYCODE_DPAD_UP_LEFT: return PlayerInput.DPAD_UP_LEFT;
            case KeyEvent.KEYCODE_DPAD_UP_RIGHT: return PlayerInput.DPAD_UP_RIGHT;
            case KeyEvent.KEYCODE_DPAD_DOWN_LEFT: return PlayerInput.DPAD_DOWN_LEFT;
            case KeyEvent.KEYCODE_DPAD_DOWN_RIGHT: return PlayerInput.DPAD_DOWN_RIGHT;
            case KeyEvent.KEYCODE_BUTTON_A: return PlayerInput.SOUTH;
            case KeyEvent.KEYCODE_BUTTON_B: return PlayerInput.EAST;
            case KeyEvent.KEYCODE_BUTTON_X: return PlayerInput.WEST;
            case KeyEvent.KEYCODE_BUTTON_Y: return PlayerInput.NORTH;
            case KeyEvent.KEYCODE_BUTTON_L1: return PlayerInput.LB;
            case KeyEvent.KEYCODE_BUTTON_R1: return PlayerInput.RB;
            case KeyEvent.KEYCODE_BUTTON_L2: return PlayerInput.LT;
            case KeyEvent.KEYCODE_BUTTON_R2: return PlayerInput.RT;
            case KeyEvent.KEYCODE_BUTTON_THUMBL: return PlayerInput.LS;
            case KeyEvent.KEYCODE_BUTTON_THUMBR: return PlayerInput.RS;
            case KeyEvent.KEYCODE_BUTTON_START: return PlayerInput.START;
            case KeyEvent.KEYCODE_BUTTON_SELECT: return PlayerInput.SELECT;
            default: return 0;
        }
    }

    private void inputCues(int rising) {
        if ((rising & PlayerGame.PICKUP) != 0) action(1,false);
        if ((rising & PlayerGame.RESET) != 0) action(2,false);
    }

    @Override public boolean dispatchKeyEvent(KeyEvent event) {
        int key = event.getKeyCode();
        if (PlayerConfig.PLAYER_POSITION_HUD && key == KeyEvent.KEYCODE_ESCAPE) {
            if (event.getAction() == KeyEvent.ACTION_DOWN && event.getRepeatCount() == 0) toggleGameplayPause();
            return true;
        }
        if (game != null) {
            int slot = keyboardSlot(key);
            int bit = gameKey(key);
            if (bit == 0 && !game.input.bound(slot)) return super.dispatchKeyEvent(event);
            // Android also delivers keyboard arrows as DPAD key codes.
            boolean arrow = PlayerInput.directions(bit)!=0 && event.isFromSource(InputDevice.SOURCE_KEYBOARD) &&
                    !event.isFromSource(InputDevice.SOURCE_GAMEPAD) &&
                    !event.isFromSource(InputDevice.SOURCE_DPAD);
            boolean down = event.getAction() == KeyEvent.ACTION_DOWN;
            if (acceptingInput && hasWindowFocus() &&
                    ((down && event.getRepeatCount() == 0) || event.getAction() == KeyEvent.ACTION_UP)) {
                inputCues(slot >= 0 ? game.input.keyboard(event.getDeviceId(),slot,down)
                                : arrow ? game.input.keyboardArrow(event.getDeviceId(),bit,down)
                                : game.input.key(event.getDeviceId(),bit,down));
            }
            return true;
        }
        if (key != KeyEvent.KEYCODE_SPACE && key != KeyEvent.KEYCODE_2) return super.dispatchKeyEvent(event);
        if (event.getAction() == KeyEvent.ACTION_DOWN && event.getRepeatCount() == 0) action(key == KeyEvent.KEYCODE_SPACE ? 1 : 2, false);
        return true;
    }

    @Override public void onBackPressed() {
        if (PlayerConfig.PLAYER_POSITION_HUD && game != null) toggleGameplayPause();
        else super.onBackPressed();
    }

    private volatile boolean gameplayPaused;

    private void toggleGameplayPause() {
        if (!PlayerConfig.PLAYER_POSITION_HUD || game == null) return;
        gameplayPaused = !gameplayPaused;
        if (controls != null) {
            controls.setGameplayPaused(gameplayPaused);
            controls.release();
        }
        rhi.enqueue(() -> {
            if (destroyed) return;
            pipeline.invalidate();
            pipeline.game(game::pauseTransition);
            controls.update(game.poses);
        });
    }

    @Override public void onInputDeviceAdded(int id) { game.input.remove(id); }
    @Override public void onInputDeviceRemoved(int id) { game.input.remove(id); }
    @Override public void onInputDeviceChanged(int id) { game.input.remove(id); }

    private static float sample(MotionEvent event, int axis, int history) {
        return history<0 ? event.getAxisValue(axis) : event.getHistoricalAxisValue(axis,history);
    }

    private int samplePad(MotionEvent event, int h) {
        return game.input.axes(event.getDeviceId(),
                sample(event,MotionEvent.AXIS_X,h), sample(event,MotionEvent.AXIS_Y,h),
                sample(event,MotionEvent.AXIS_HAT_X,h), sample(event,MotionEvent.AXIS_HAT_Y,h),
                sample(event,MotionEvent.AXIS_Z,h), sample(event,MotionEvent.AXIS_RZ,h),
                Math.max(sample(event,MotionEvent.AXIS_LTRIGGER,h),sample(event,MotionEvent.AXIS_BRAKE,h)),
                Math.max(sample(event,MotionEvent.AXIS_RTRIGGER,h),sample(event,MotionEvent.AXIS_GAS,h)));
    }

    @Override public boolean dispatchGenericMotionEvent(MotionEvent event) {
        if (game == null || !event.isFromSource(InputDevice.SOURCE_JOYSTICK))
            return super.dispatchGenericMotionEvent(event);
        if (!acceptingInput || !hasWindowFocus()) return true;
        int id = event.getDeviceId();
        if (event.getActionMasked() == MotionEvent.ACTION_CANCEL) {
            game.input.remove(id);
            return true;
        }
        if (event.getActionMasked() != MotionEvent.ACTION_MOVE)
            return super.dispatchGenericMotionEvent(event);
        // Keep the full coalesced history: a short flick can start and end between frames.
        int rising=0;
        synchronized (game.input) {
            for (int h=0;h<event.getHistorySize();h++) rising |= samplePad(event,h);
            rising |= samplePad(event,-1);
        }
        inputCues(rising);
        return true;
    }

    private void releaseInput() {
        if (controls != null) {
            game.input.clear();
            controls.release();
        }
    }

    private void traceState(String source) { traceState(source, frame); }

    private void traceState(String source, long number) {
        if ((PlayerConfig.DEVELOPMENT || probe != null) && behavior.active()) {
            GameLogger.i(TAG, "Behavior " + source + " id=" + behavior.id() + " age=" + behavior.age() +
                    " phase=" + behavior.phase() + " rgb=" + behavior.rgb() + " lift=" + behavior.lift() +
                    " paused=" + paused + " frame=" + number);
        }
    }

    private void action(int cue, boolean tap) {
        PlayerAudio player = audio;
        // A cue belongs to one complete rendered generation.
        if (player == null) return;
        rhi.enqueue(() -> {
            if (destroyed || player != audio) return;
            pipeline.awaitGame();
            if (behavior.active()) {
                pipeline.invalidate();
                pipeline.game(() -> behavior.event(cue));
                traceState(cue == 1 ? "primary" : "secondary");
            } else if (tap) {
                pipeline.invalidate();
                paused = !paused;
                if (PlayerConfig.DEVELOPMENT) GameLogger.i(TAG, "Tap paused=" + paused);
            }
            player.play(bank, cue);
        });
    }

    @Override protected void onResume() {
        super.onResume();
        if (inputs != null) inputs.registerInputDeviceListener(this,null);
        acceptingInput = true;
        PlayerLog.info(PlayerLog.Event.RESUME,0);
        audio = new PlayerAudio(PlayerConfig.DEVELOPMENT || probe != null);
        updates.start(getApplicationContext());
        if (presentation != null) presentation.start();
        if (signedCode != null) signedCode.start();
        getWindow().getDecorView().setSystemUiVisibility(View.SYSTEM_UI_FLAG_FULLSCREEN
                | View.SYSTEM_UI_FLAG_HIDE_NAVIGATION | View.SYSTEM_UI_FLAG_IMMERSIVE_STICKY);
        rhi.enqueue(() -> {
            pipeline.invalidate();
            last = 0;
            traceState("resume");
        });
        rhi.resume();
    }

    @Override public void onWindowFocusChanged(boolean focused) {
        super.onWindowFocusChanged(focused);
        if (!focused) releaseInput();
    }

    @Override protected void onDestroy() {
        PlayerLog.info(PlayerLog.Event.DESTROY,0);
        destroyed = true;
        if (presentation != null) presentation.stop();
        if (signedCode != null) signedCode.stop();
        rhi.shutdown();
        super.onDestroy();
    }

    @Override protected void onPause() {
        PlayerLog.info(PlayerLog.Event.PAUSE,0);
        acceptingInput = false;
        if (inputs != null) inputs.unregisterInputDeviceListener(this);
        releaseInput();
        rhi.pause();
        audio.close();
        audio = null;
        updates.stop();
        if (presentation != null) presentation.stop();
        if (signedCode != null) signedCode.stop();
        super.onPause();
    }

    @Override public void pauseFrames() {
        pipeline.invalidate();
        last = 0;
    }

    @Override public void closeSurface() {
        try { pauseFrames(); }
        finally {
            long previous = device;
            device = 0;
            meshId = textureId = 0;
            if (previous != 0) Vulkan.close(previous);
        }
    }

    @Override public void closeSession() { pipeline.close(releaseGame); }

    @Override public void openSurface(Surface surface) {
        pipeline.invalidate();
        device = Vulkan.open(surface, getAssets(), PlayerConfig.SPRITES,
                PlayerConfig.PARTICLES, PlayerConfig.POST || presentation != null, probe != null);
        if (device == 0) throw new IllegalStateException("Cannot open Vulkan surface");
        renderer = Vulkan.name(device);
        failedUpload = null;
        rejectedVersion = rejectedTextureVersion = 0;
        // A new Surface must restore the active asset pair without rebinding
        // the embedded state machine or consuming elapsed background time.
        float[] mesh = liveMesh;
        UpdateManifest.Texture base = liveMesh == null && PlayerConfig.BUNDLED
                ? PlayerUpdate.bundledTexture(this) : liveTexture;
        boolean independent = !PlayerConfig.BUNDLE_MODE && (PlayerConfig.DEVELOPMENT || !PlayerConfig.URL.isEmpty());
        int layers = independent || base == null ? 1 : base.layers;
        if (mesh == null) {
            if (PlayerConfig.SCENE_BYTES != 0) {
                try (java.io.InputStream source = getAssets().open("base.bemesh")) {
                    mesh = UpdateManifest.bundledScene(source, PlayerConfig.SCENE_BYTES, PlayerConfig.SCENE_HASH, layers);
                } catch (Exception e) {
                    throw new IllegalStateException("Required base.bemesh unavailable or invalid", e);
                }
                GameLogger.i(TAG, "BE2 bundled sha256=" + PlayerConfig.SCENE_HASH + " bytes=" + PlayerConfig.SCENE_BYTES);
            } else {
                throw new IllegalStateException("Missing packaged scene");
            }
        } else {
            UpdateManifest.validateScene(mesh, layers);
        }
        if (base != null) {
            uploadTexture(base);
            if (liveMesh == null) GameLogger.i(TAG, "BE3 bundled size=" + base.width + "x" + base.height + " layers=" + base.layers);
        } else {
            bindTexture(Vulkan.texture(device,1,1,1,new byte[] {-1,-1,-1,-1},0));
        }
        if (liveMesh == null) {
            pipeline.game(() -> {
                game.open(referenceGame,signedCode);
                if (presentation != null) presentation.openRuntime();
                if (probe != null || PlayerConfig.DEVELOPMENT) {
                    PlayerBehavior.verify(game::behaviorStep);
                    GameLogger.i(TAG, "Wang AOT behavior vectors passed");
                }
            });
            if (referenceGame) GameLogger.i(TAG, PlayerConfig.SPRITES ? "Wang AOT sprite movement and reset passed" :
                    "Wang AOT 24 right, pickup and reset passed");
        }
        bindGeometry(!PlayerConfig.SPRITES ? prepareGeometry(mesh) : 0, mesh, true);
        if (PlayerConfig.PARTICLES && particles == null)
            particles = PlayerConfig.DEVELOPMENT ?
                    new ParticleProbe(probe != null && getIntent().getBooleanExtra("beLiveParticles", false)) :
                    new ParticleBatch();
        PlayerLog.info(PlayerLog.Event.VULKAN_READY,vertexCount / 3);
        GameLogger.i(TAG, "Vulkan 1.0 renderer=" + renderer +
                (!PlayerConfig.SPRITES ? " triangles=" + vertexCount / 3 : " pipeline=sprites") + " probe=" + (probe != null));
        frame = cpuTotal = last = 0;
    }

    private int prepareGeometry(float[] data) {
        return Vulkan.mesh(device,data,PlayerBehavior.vertexStart(data));
    }

    private void bindGeometry(int buffer, float[] data, boolean cold) {
        if (PlayerConfig.SPRITES) {
            // Retain the verified companion BE2 for bundle integrity only, never draw it.
            liveMesh = data;
            return;
        }
        ambient = data[20];
        vertexCount = (data.length - PlayerBehavior.vertexStart(data)) / 11;
        if (data != liveMesh) {
            pipeline.game(() -> {
                traceState("before");
                boolean retained = behavior.bind(data, cold);
                traceState(retained ? "retained" : "initial");
            });
            liveMesh = data;
        }
        int previous = meshId;
        meshId = buffer;
        if (previous != 0) Vulkan.release(device,previous);
    }

    private int prepareTexture(UpdateManifest.Texture texture) {
        return Vulkan.texture(device,texture.width,texture.height,texture.layers,texture.data,12);
    }

    private void bindTexture(int texture) {
        int previous = textureId;
        textureId = texture;
        if (previous != 0) Vulkan.release(device,previous);
    }

    private void uploadTexture(UpdateManifest.Texture texture) {
        bindTexture(prepareTexture(texture));
        liveTexture = texture;
    }

    private int activeSpeed, activeQualityTier = -1, lastRateVersion = -1;
    private int[] cachedQuality;

    // BPQ1 four-tier presentation scaling; simulation ticks stay fixed.
    private void applyQuality(int[] quality) {
        int percent = quality == null ? 100 : Math.max(50, Math.min(200, quality[2]));
        view.post(() -> {
            if (destroyed) return;
            int w = view.getWidth(), h = view.getHeight();
            if (w <= 0 || h <= 0) return;
            int rw = Math.max(64, (w * percent) / 100);
            int rh = Math.max(64, (h * percent) / 100);
            view.getHolder().setFixedSize(rw, rh);
        });
    }

    // A bundle boundary is fenced. The RHI owner prepares uploads and commits
    // the signed release. Every operation involving Wang stays on Game.
    private final class GameRelease {
        final BundleStore.Release next;
        long staged;
        int space;
        boolean applied;
        GameRelease(BundleStore.Release next) { this.next = next; }

        void prepare() {
            if (PlayerConfig.PARTICLES) {
                int[] settings = next.catalog.emitter();
                staged = ParticleBatch.candidate(game.emitter, settings);
                if (staged == 0) throw new IllegalStateException("Emitter preparation failed");
                space = ParticleBatch.space(staged);
                int expected = settings == null ? game.particleMode() : settings[0] == 0 ? 0 : settings[1] + 1;
                if (space != expected) throw new IllegalStateException("Wrong emitter space");
            }
        }
        void apply() {
            if (game == null) return;
            game.setSpeed(next.catalog.speed);
            applied = true;
            int[] quality = next.catalog.quality();
            if (quality != null) game.quality = quality;
        }
        void rollback() {
            if (PlayerConfig.PARTICLES && staged != 0 && staged != game.emitter) ParticleBatch.destroy(staged);
            if (applied) {
                game.setSpeed(activeSpeed);
                game.quality = activeQualityTier < 0 ? null : cachedQuality;
            }
        }
        void publish() {
            if (PlayerConfig.PARTICLES) {
                long previous = game.emitter;
                game.emitter = staged;
                game.particleSpace = space;
                if (previous != staged) ParticleBatch.destroy(previous);
                if (PlayerConfig.DEVELOPMENT)
                    ((ParticleProbe)particles).activated(game,next.index.version,previous == staged);
            }
        }
    }

    private void applyBundle() {
        BundleStore owner = PlayerUpdate.store;
        if (owner == null) return;
        BundleStore.Release next = owner.next();
        if (next == null || next.index.version <= activeVersion || next == failedUpload) return;
        int buffer = 0, texture = 0;
        GameRelease candidate = new GameRelease(next);
        boolean committed;
        try {
            pipeline.game(candidate::prepare);
            // Do not modify live vertex pointers, uniforms or ownership until both uploads succeed.
            if (!PlayerConfig.SPRITES) buffer = prepareGeometry(next.mesh);
            texture = prepareTexture(next.texture);
            pipeline.game(candidate::apply);
            committed = owner.commit(next);
        } catch (IOException | IllegalStateException error) {
            pipeline.game(candidate::rollback);
            if (candidate.applied) applyQuality(game.quality);
            if (texture != 0) Vulkan.release(device,texture);
            if (buffer != 0) Vulkan.release(device,buffer);
            owner.reject(next);
            failedUpload = next;
            GameLogger.w(TAG, "BE4 preparation failed; keeping v" + activeVersion, error);
            PlayerLog.warn(PlayerLog.Event.GPU_REJECTED,4);
            return;
        }
        failedUpload = null;
        pipeline.game(candidate::publish);
        bindGeometry(buffer, next.mesh, !committed);
        liveTexture = next.texture;
        bindTexture(texture);
        bundleColor = next.color;
        bank = next.audio == null ? baseBank : next.audio;
        activeVersion = next.index.version;
        PlayerLog.info(PlayerLog.Event.BUNDLE_ACTIVE,activeVersion);
        activeSpeed = next.catalog.speed;
        activeQualityTier = next.catalog.qualityTier;
        cachedQuality = next.catalog.quality();
        applyQuality(cachedQuality);
        if (cachedQuality != null) {
            GameLogger.i(TAG, "BE4 quality v" + activeVersion + " tier=" + activeQualityTier +
                    " mask=" + cachedQuality[1] + " scale=" + cachedQuality[2] + " gi=" + cachedQuality[8]);
        }
        if (game != null && PlayerConfig.DEVELOPMENT) {
            GameLogger.i(TAG, "Wang tuning v" + activeVersion + " speed=" + activeSpeed + " " + game.state());
        }
        if (committed) PlayerUpdate.pruneCommittedChunks(owner);
        GameLogger.i(TAG, "BE4 active v" + activeVersion + " triangles=" + vertexCount / 3 + " tint=" + bundleColor +
                " texture=" + next.texture.width + "x" + next.texture.height + " frame=" + frame +
                " audio=" + (bank == null ? "none" : bank.version) +
                (next.catalog.group.isEmpty() ? "" : " group=" + next.catalog.group) + " layers=" + next.texture.layers + " speed=" + activeSpeed);
    }

    private void applyTexture() {
        UpdateManifest.Texture next = PlayerUpdate.texture;
        if (next == null || next.version <= textureVersion || next.version == rejectedTextureVersion) return;
        try {
            uploadTexture(next);
            textureVersion = next.version;
            PlayerLog.info(PlayerLog.Event.TEXTURE_ACTIVE,textureVersion);
            GameLogger.i(TAG, "BE3 active version=" + textureVersion + " size=" + next.width + "x" + next.height +
                    " frame=" + frame + " scene=" + activeVersion + " tint=" + PlayerUpdate.color + " layers=" + next.layers);
        } catch (IllegalStateException e) {
            rejectedTextureVersion = next.version;
            PlayerLog.warn(PlayerLog.Event.GPU_REJECTED,3);
            GameLogger.w(TAG, "BE3 upload failed; keeping GPU texture v" + textureVersion, e);
        }
    }

    private void applyScene() {
        PlayerUpdate.Scene next = PlayerUpdate.scene;
        if (next == null || next.version <= activeVersion || next.version == rejectedVersion) return;
        try {
            bindGeometry(!PlayerConfig.SPRITES ? prepareGeometry(next.data) : 0, next.data, next.restored);
            activeVersion = next.version;
            PlayerLog.info(PlayerLog.Event.MESH_ACTIVE,activeVersion);
            GameLogger.i(TAG, "BE2 active version=" + activeVersion + " triangles=" + vertexCount / 3 + " frame=" + frame);
        } catch (IllegalStateException e) {
            rejectedVersion = next.version;
            PlayerLog.warn(PlayerLog.Event.GPU_REJECTED,2);
            GameLogger.w(TAG, "BE2 upload failed; keeping GPU scene v" + activeVersion, e);
        }
    }

    @Override public void onSurfaceChanged(int w, int h) {
        pipeline.invalidate();
        surfaceWidth = w;
        surfaceHeight = h;
        last = 0;
    }

    // Fixed storage. Game publishes the raw pose/instance rows. Only Render
    // derives uniforms, instance ranges and the projected particle stream.
    // No native Wang handle is passed to prepare() or presentation.
    private final class SceneFrame extends FramePipeline.Frame {
        final float[] poses = new float[68];
        final float[] vp = PlayerConfig.PARTICLES ? new float[16] : null;
        final float[] cinematic = presentation != null && !PlayerConfig.SPRITES ? new float[16] : null;
        final int[] post = presentation != null ? new int[11] : null;
        final ByteBuffer instances = PlayerConfig.SPRITES ?
                ByteBuffer.allocateDirect(1024 * 8 * Float.BYTES).order(ByteOrder.nativeOrder()) : null;
        final ByteBuffer rows = PlayerConfig.PARTICLES ?
                ByteBuffer.allocateDirect(ParticleBatch.ROW_BYTES).order(ByteOrder.nativeOrder()) : null;
        boolean captureOnly, pauseGame, running, buttonsChanged, cinematicCamera;
        long number, presented, elapsedNanos, gameElapsed, particleTick, particleHash, cpuNanos;
        int indirect, w, h, phase, tint, behaviorTint, lift, spriteCount, space, entries, particleCount;
        float angle, ratio, offset, fit;
        String debugState;
        byte[] hudFrame;

        void configure(long delta, long duration, boolean initial) {
            w = width;
            h = height;
            number = frame;
            presented = number + (pipeline.mode != FramePipeline.Mode.SOLO && probe == null && !initial ? 1 : 0);
            elapsedNanos = delta;
            gameElapsed = duration;
            pauseGame = gameplayPaused;
            captureOnly = initial;
            tint = PlayerConfig.BUNDLE_MODE ? bundleColor : PlayerUpdate.color;
        }

        private void advanceGame() {
            int before = (int)game.poses[0];
            if (PlayerConfig.PLAYER_POSITION_HUD && pauseGame) game.pauseFrame();
            else if (PlayerConfig.PARTICLES && PlayerConfig.DEVELOPMENT && particleSample >= 0)
                ParticleProbe.step(game,particleSample);
            else game.advance(gameElapsed);
            if (PlayerConfig.DEVELOPMENT && PlayerConfig.SPRITES && game.ticks > 0 && game.buttons == 0 &&
                    game.poses[2] == 0 && (activeVersion != lastRateVersion || number % 60 == 0)) {
                GameLogger.i(TAG, "Wang rate v" + activeVersion + " speed=" + activeSpeed + " before=" + before +
                        " steps=" + game.ticks + " after=" + (int)game.poses[0] + " frame=" + number);
                lastRateVersion = activeVersion;
            }
            int status = !PlayerConfig.SPRITES ? -1 : (int)game.poses[2];
            if ((probe != null || PlayerConfig.DEVELOPMENT) &&
                    (game.buttons != game.lastButtons || activeVersion != lastVersion || number == 0 || status != lastStatus)) {
                GameLogger.i(TAG,"Wang game v" + activeVersion + " " + game.state() + " frame=" + number);
            }
            lastVersion = activeVersion;
            lastStatus = status;
        }

        @Override public void run() {
            boolean timed = pipeline.mode != FramePipeline.Mode.SOLO;
            long start = timed ? android.os.Debug.threadCpuTimeNanos() : 0;
            if (!captureOnly) {
                if (elapsedNanos > 0 && particleSample < 0) {
                    if (behavior.active()) {
                        int previous = behavior.id();
                        behavior.advance(elapsedNanos);
                        if (behavior.id() != previous) traceState("timer", number);
                    } else if (!paused) elapsed += Math.min(elapsedNanos, 100_000_000L);
                }
                if (game != null) advanceGame();
            }
            if (game != null) {
                System.arraycopy(game.poses, 0, poses, 0, poses.length);
                if(hud!=null) hudFrame=game.hud(hud.packet(w,h),hud.date);
                if (instances != null) {
                    instances.clear();
                    spriteCount = game.sprites(w,h,instances);
                    if ((probe != null || PlayerConfig.DEVELOPMENT) && (presented == 0 || presented == 24 || presented == 119))
                        debugState = game.state();
                }
            }
            if (presentation != null) {
                int rising = game.buttons & ~game.lastButtons;
                int signals = (rising & PlayerGame.PICKUP) != 0 ? 1 : 0;
                if ((rising & PlayerGame.RESET) != 0) signals |= 2;
                cinematicCamera = presentation.renderTick(captureOnly ? 0 : game.ticks,signals,(int)poses[1],cinematic,post);
            }
            if (instances == null) {
                indirect = game.light();
                running = behavior.active();
                if (running) {
                    phase = behavior.phase();
                    behaviorTint = behavior.rgb();
                    lift = behavior.lift();
                } else angle = game.yaw(elapsed / 1_000_000L);
            }
            if (PlayerConfig.PARTICLES) {
                space = game.particleSpace;
                if (space == 1) System.arraycopy(cinematicCamera ? cinematic : liveMesh,0,vp,0,16);
                entries = space == 0 ? 0 : ParticleBatch.snapshot(game.emitter, rows);
                if (entries < 0 || entries > 4096) throw new IllegalStateException("Invalid Wang particle snapshot");
                if (PlayerConfig.DEVELOPMENT) {
                    buttonsChanged = game.buttons != game.lastButtons;
                    particleTick = ParticleBatch.tick(game.emitter);
                    if (((ParticleProbe)particles).needsHash(space, particleTick, buttonsChanged, particleSample, presented))
                        particleHash = ParticleBatch.hash(game.emitter);
                }
            }
            cpuNanos = timed ? android.os.Debug.threadCpuTimeNanos() - start : 0;
        }

        @Override void prepare() {
            boolean timed = pipeline.mode == FramePipeline.Mode.SPLIT;
            long start = timed ? android.os.Debug.threadCpuTimeNanos() : 0;
            ratio = (float)h / w;
            fit = PlayerConfig.GAME && h > w ? (float)w / h : 1f;
            if (instances != null) {
                instances.limit(spriteCount * 8 * Float.BYTES);
            } else {
                offset = running ? lift / 1000f : 0f;
                if (running) {
                    angle = (float)Math.toRadians(phase);
                    if (behaviorTint >= 0) tint = behaviorTint;
                }
            }
            if (PlayerConfig.PARTICLES)
                particleCount = ((ParticleBatch)particles).prepare(rows,entries,space == 2,vp,w,h,cinematicCamera ? 0 : poses[0]);
            if (timed) cpuNanos += android.os.Debug.threadCpuTimeNanos() - start;
        }
    }

    @Override public void onDrawFrame(long frameTimeNanos) {
        long drawable = Vulkan.drawableSize(device,surfaceWidth,surfaceHeight);
        if(drawable==0){last=0;return;}
        int w=(int)(drawable>>>32), h=(int)drawable;
        if(width!=w || height!=h){
            pipeline.invalidate();
            width=w; height=h; last=0;
        }
        long cpu = android.os.Debug.threadCpuTimeNanos();
        long now = frameTimeNanos;
        if (frame == 0) started = now;
        pipeline.awaitGame();
        long delta = last == 0 ? 0 : now - last;
        long gameElapsed = updates.recovering() ? 0 : delta;
        last = now;
        int generation = activeVersion;
        if (PlayerConfig.BUNDLE_MODE) applyBundle();
        else {
            applyScene();
            applyTexture();
            UpdateManifest.Bank next = PlayerUpdate.audio;
            if (next != null && next != bank) {
                bank = next;
                PlayerLog.info(PlayerLog.Event.AUDIO_ACTIVE,bank.version);
                GameLogger.i(TAG, "BE5 active version=" + bank.version + " cues=" + bank.ids.length + " frame=" + frame);
            }
        }
        if (activeVersion != generation) pipeline.invalidate();
        nextFrame.configure(delta, gameElapsed, false);
        if (pipeline.needsSeed()) otherFrame.configure(0, 0, true);
        SceneFrame ready = (SceneFrame)pipeline.produce(nextFrame,otherFrame,probe != null);
        SceneFrame swap = nextFrame;
        nextFrame = otherFrame;
        otherFrame = swap;
        if (!Vulkan.begin(device,width,height,meshId,textureId,ready.poses,ambient,ready.ratio,ready.angle,
                ready.tint,ready.offset,ready.fit,ready.indirect,ready.instances,ready.spriteCount,
                ready.cinematicCamera ? ready.cinematic : null)) return;
        if (game != null) controls.update(ready.poses);
        if(hud!=null) hud.publish(ready.hudFrame);
        if (PlayerConfig.SPRITES && (probe != null || PlayerConfig.DEVELOPMENT) &&
                (frame == 0 || frame == 24 || frame == 119)) {
            GameLogger.i(TAG, "Wang GPU sprite instances=" + ready.spriteCount + " draws=1 size=" + width + "x" + height +
                    " frame=" + frame + " " + ready.debugState);
        }
        if (PlayerConfig.PARTICLES) {
            if (PlayerConfig.DEVELOPMENT)
                ((ParticleProbe)particles).present(ready.particleCount,ready.space,ready.particleTick,ready.particleHash,
                        ready.buttonsChanged,width,height,device,particleSample,frame);
            else ((ParticleBatch)particles).render(ready.particleCount,ready.space == 2,device);
            if (PlayerConfig.DEVELOPMENT && particleSample >= 0 && ++particleSample == 18) {
                particleSample = -1;
                last = 0; // Exclude synchronous readback time from the next simulation tick.
            }
        }
        if (presentation != null) Vulkan.postPresentation(device,ready.post);
        else if (PlayerConfig.POST) Vulkan.post(device);
        if (probe != null && (frame == 0 || frame == 24)) {
            int size = Math.max(1,Math.min(256, Math.min(width, height) / 2));
            probe.clear();
            int center = game == null ? width * 2 / 5 : width / 2;
            Vulkan.read(device,center - size / 2,height / 2 - size / 2,size,size,probe);
            probe.limit(size * size * 4);
            GameLogger.i(TAG, "Wang AOT tick=" + frame + " frame=" + Integer.toHexString(probe.hashCode()));
        }
        Vulkan.end(device);
        workerCpu = ready.cpuNanos;
        cpuTotal += android.os.Debug.threadCpuTimeNanos() - cpu + workerCpu;
        if (++frame == 120 || frame % 1800 == 0) {
            GameLogger.i(TAG, "frames=" + frame + " avgCpuUs=" + cpuTotal / frame / 1000 +
                    " avgFrameUs=" + (now - started) / (frame - 1) / 1000 + " intervalMs=" +
                    (now - started) / 1_000_000 + " size=" + width + "x" + height);
        }
    }
}
