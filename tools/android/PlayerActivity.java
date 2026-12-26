package com.blackengine.player;

import android.app.Activity;
import android.opengl.GLSurfaceView;
import android.os.Bundle;
import android.util.Log;
import android.hardware.input.InputManager;
import android.view.InputDevice;
import android.view.KeyEvent;
import android.view.MotionEvent;
import android.view.View;
import android.view.WindowManager;
import java.io.BufferedReader;
import java.io.InputStreamReader;
import java.io.IOException;
import java.nio.ByteBuffer;
import java.nio.ByteOrder;
import java.nio.FloatBuffer;
import java.nio.charset.StandardCharsets;
import javax.microedition.khronos.egl.EGLConfig;
import javax.microedition.khronos.opengles.GL10;
import static android.opengl.GLES30.*;

/** Android lifecycle and GL presentation. The Wang AOT library owns geometry and animation. */
public final class PlayerActivity extends Activity implements GLSurfaceView.Renderer, InputManager.InputDeviceListener {
    private InputManager inputs;
    private boolean acceptingInput;
    static { System.loadLibrary("wang_embed"); System.loadLibrary("blackengine"); }
    private static native void initialize();
    private static native float[] geometry();
    private static native float yaw(long elapsedMillis);
    private static native long step(long cursor, long ticks, long event, long after, long next,
                                    long primary, long secondary, long speed);
    private final PlayerBehavior behavior = new PlayerBehavior(PlayerActivity::step);
    private int liftLocation, posesLocation, fitLocation;
    private PlayerGame game;
    private final SpriteBatch sprites = PlayerConfig.SPRITES ? new SpriteBatch() : null;
    // No retained ParticleBatch field descriptor: inactive APKs omit that class.
    private Object particles;
    private Object post; // Likewise, PostPass and its shaders ship only when enabled.
    private int particleSample = -1;
    private PlayerControls controls;
    private boolean referenceGame;
    private int lastVersion = -1, lastStatus = -1;
    private float[] liveMesh;
    private UpdateManifest.Texture liveTexture;
    private static final String TAG = "BlackEngine";
    private final PlayerUpdate updates = new PlayerUpdate();
    private GLSurfaceView view;
    private boolean paused;
    private int program, frameLocation, width, height, vertexCount, vertexBuffer, activeVersion, rejectedVersion;
    private int textureId, textureVersion, rejectedTextureVersion;
    private int bundleColor = -1;
    private BundleStore.Release failedUpload;
    private float ambient;
    private long frame, last, elapsed, started, cpuTotal;
    private ByteBuffer probe;
    private volatile PlayerAudio audio;
    private UpdateManifest.Bank baseBank, bank;

    @Override protected void onCreate(Bundle saved) {
        super.onCreate(saved);
        game = PlayerConfig.GAME ? new PlayerGame(getAssets()) : null;
        PlayerLog.start(this);
        if (getIntent().getBooleanExtra("beProbe", false)) {
            IdentityProbe.report(this);
            probe = ByteBuffer.allocateDirect(256 * 256 * 4);
        }
        baseBank = bank = PlayerUpdate.bundledAudio(this);
        referenceGame = PlayerConfig.DEVELOPMENT && probe != null && getIntent().getBooleanExtra("beGameProbe", false);
        if (PlayerConfig.PARTICLES && PlayerConfig.DEVELOPMENT && probe != null && getIntent().getBooleanExtra("beParticles", false))
            particleSample = 0;
        view = new GLSurfaceView(this);
        view.setEGLContextClientVersion(3);
        view.setEGLConfigChooser(8, 8, 8, 8, 24, 0);
        view.setRenderer(this);
        if (game != null) {
            inputs = (InputManager)getSystemService(INPUT_SERVICE);
            controls = new PlayerControls(this, game, cue -> action(cue, false), this::toggleGameplayPause);
            android.widget.FrameLayout layout = new android.widget.FrameLayout(this);
            layout.addView(view);
            layout.addView(controls);
            setContentView(layout);
        } else {
            view.setOnClickListener(v -> action(1, true));
            view.setOnLongClickListener(v -> { action(2, false); return true; });
            setContentView(view);
        }
        getWindow().addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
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
        view.queueEvent(() -> {
            game.pauseTransition();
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
        // Keep the full coalesced history: a short flick can start and end between GL frames.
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

    private void traceState(String source) {
        if ((PlayerConfig.DEVELOPMENT || probe != null) && behavior.active()) {
            Log.i(TAG, "Behavior " + source + " id=" + behavior.id() + " age=" + behavior.age() +
                    " phase=" + behavior.phase() + " rgb=" + behavior.rgb() + " lift=" + behavior.lift() +
                    " paused=" + paused + " frame=" + frame);
        }
    }

    private void action(int cue, boolean tap) {
        PlayerAudio player = audio;
        // A cue belongs to one complete rendered generation.
        if (player == null) return;
        view.queueEvent(() -> {
            if (player != audio) return;
            if (behavior.active()) {
                behavior.event(cue);
                traceState(cue == 1 ? "primary" : "secondary");
            } else if (tap) {
                paused = !paused;
                if (PlayerConfig.DEVELOPMENT) Log.i(TAG, "Tap paused=" + paused);
            }
            player.play(bank, cue);
            view.requestRender();
        });
    }

    @Override protected void onResume() {
        super.onResume();
        if (inputs != null) inputs.registerInputDeviceListener(this,null);
        acceptingInput = true;
        PlayerLog.info(PlayerLog.Event.RESUME,0);
        audio = new PlayerAudio(PlayerConfig.DEVELOPMENT || probe != null);
        updates.start(getApplicationContext());
        getWindow().getDecorView().setSystemUiVisibility(View.SYSTEM_UI_FLAG_FULLSCREEN
                | View.SYSTEM_UI_FLAG_HIDE_NAVIGATION | View.SYSTEM_UI_FLAG_IMMERSIVE_STICKY);
        view.queueEvent(() -> {
            last = 0;
            traceState("resume");
        });
        view.onResume();
    }

    @Override public void onWindowFocusChanged(boolean focused) {
        super.onWindowFocusChanged(focused);
        if (!focused) releaseInput();
    }

    @Override protected void onDestroy() {
        PlayerLog.info(PlayerLog.Event.DESTROY,0);
        // onPause has already suspended the renderer and drained the last in-flight step.
        if (game != null) game.close();
        super.onDestroy();
    }

    @Override protected void onPause() {
        PlayerLog.info(PlayerLog.Event.PAUSE,0);
        acceptingInput = false;
        if (inputs != null) inputs.unregisterInputDeviceListener(this);
        releaseInput();
        audio.close();
        audio = null;
        updates.stop();
        view.onPause();
        super.onPause();
    }

    private int shader(int kind, String name) {
        StringBuilder text = new StringBuilder();
        try (BufferedReader in = new BufferedReader(new InputStreamReader(
                getAssets().open(name), StandardCharsets.UTF_8))) {
            String line;
            while ((line = in.readLine()) != null) text.append(line).append('\n');
        } catch (IOException e) {
            throw new IllegalStateException("Cannot read shader " + name, e);
        }
        int id = glCreateShader(kind);
        glShaderSource(id, text.toString());
        glCompileShader(id);
        int[] ok = new int[1];
        glGetShaderiv(id, GL_COMPILE_STATUS, ok, 0);
        if (ok[0] == 0) throw new IllegalStateException(glGetShaderInfoLog(id));
        return id;
    }

    private int link(String pipeline) {
        int vertex = shader(GL_VERTEX_SHADER, pipeline + ".vert");
        int fragment = shader(GL_FRAGMENT_SHADER, pipeline + ".frag");
        int program = glCreateProgram();
        glAttachShader(program, vertex);
        glAttachShader(program, fragment);
        glLinkProgram(program);
        glDeleteShader(vertex);
        glDeleteShader(fragment);
        int[] id = new int[1];
        glGetProgramiv(program, GL_LINK_STATUS, id, 0);
        if (id[0] == 0) throw new IllegalStateException(glGetProgramInfoLog(program));
        return program;
    }

    @Override public void onSurfaceCreated(GL10 ignored, EGLConfig config) {
        program = link(sprites == null ? "player" : "sprite");
        if (PlayerConfig.POST) post = new PostPass(link("post"));
        glUseProgram(program);
        frameLocation = glGetUniformLocation(program, "frame");
        posesLocation = glGetUniformLocation(program, "poses[0]");
        fitLocation = glGetUniformLocation(program, "gameFit");
        if (sprites == null && (posesLocation < 0 || fitLocation < 0)) throw new IllegalStateException("missing actor uniforms");
        liftLocation = glGetUniformLocation(program, "lift");
        if (sprites == null && liftLocation < 0) throw new IllegalStateException("missing lift uniform");
        failedUpload = null;
        vertexBuffer = rejectedVersion = textureId = rejectedTextureVersion = 0;
        glUniform1i(glGetUniformLocation(program, "detailMap"), 0);
        // On GL context recreation, restore the actual active pair. Do not briefly
        // rebind the embedded state machine or consume elapsed background time.
        float[] mesh = liveMesh;
        UpdateManifest.Texture base = liveMesh == null && PlayerConfig.BUNDLED
                ? PlayerUpdate.bundledTexture(this) : liveTexture;
        boolean independent = !PlayerConfig.BUNDLE_MODE && (PlayerConfig.DEVELOPMENT || !PlayerConfig.URL.isEmpty());
        int layers = independent || base == null ? 1 : base.layers;
        if (mesh == null) {
            initialize();
            if (PlayerConfig.SCENE_BYTES != 0) {
                try (java.io.InputStream source = getAssets().open("base.bemesh")) {
                    mesh = UpdateManifest.bundledScene(source, PlayerConfig.SCENE_BYTES, PlayerConfig.SCENE_HASH, layers);
                } catch (Exception e) {
                    throw new IllegalStateException("Required base.bemesh unavailable or invalid", e);
                }
                Log.i(TAG, "BE2 bundled sha256=" + PlayerConfig.SCENE_HASH + " bytes=" + PlayerConfig.SCENE_BYTES);
            } else {
                mesh = geometry();
                UpdateManifest.validateScene(mesh, layers);
            }
        } else {
            UpdateManifest.validateScene(mesh, layers);
        }
        if (base != null) {
            uploadTexture(base);
            if (liveMesh == null) Log.i(TAG, "BE3 bundled size=" + base.width + "x" + base.height + " layers=" + base.layers);
        } else {
            uploadTexture(1, 1, 1, ByteBuffer.wrap(new byte[] {-1, -1, -1, -1}));
        }
        if ((probe != null || PlayerConfig.DEVELOPMENT) && game == null) {
            PlayerBehavior.verify(PlayerActivity::step);
            Log.i(TAG, "Wang AOT behavior vectors passed");
        }
        if (game != null && liveMesh == null) {
            game.open(referenceGame);
            if (referenceGame) Log.i(TAG, sprites != null ? "Wang AOT sprite movement and reset passed" :
                    "Wang AOT 24 right, pickup and reset passed");
        }
        if (sprites != null) sprites.open(program);
        else {
            glEnable(GL_DEPTH_TEST);
            glEnable(GL_CULL_FACE);
        }
        bindGeometry(sprites == null ? prepareGeometry(mesh) : 0, mesh, true);
        if (PlayerConfig.PARTICLES)
            particles = PlayerConfig.DEVELOPMENT ?
                    new ParticleProbe(probe != null && getIntent().getBooleanExtra("beLiveParticles", false)) :
                    new ParticleBatch();
        glClearColor(21f / 255f, 33f / 255f, 56f / 255f, 1f);
        checkGL();
        PlayerLog.info(PlayerLog.Event.GLES_READY,vertexCount / 3);
        Log.i(TAG, glGetString(GL_VERSION) + " renderer=" + glGetString(GL_RENDERER) +
                (sprites == null ? " triangles=" + vertexCount / 3 : " pipeline=sprites") + " probe=" + (probe != null));
        frame = cpuTotal = last = 0;
    }

    private int prepareGeometry(float[] data) {
        int start = PlayerBehavior.vertexStart(data);
        int count = (data.length - start) / 11;
        FloatBuffer buffer = ByteBuffer.allocateDirect(count * 44)
                .order(ByteOrder.nativeOrder()).asFloatBuffer();
        buffer.put(data, start, count * 11);
        buffer.position(0);
        int[] id = new int[1];
        glGenBuffers(1, id, 0);
        glBindBuffer(GL_ARRAY_BUFFER, id[0]);
        glBufferData(GL_ARRAY_BUFFER, count * 44, buffer, GL_STATIC_DRAW);
        // Do not change the live attribute bindings until the new GPU buffer is complete.
        try { checkGL(); }
        catch (IllegalStateException e) {
            glDeleteBuffers(1, id, 0);
            glBindBuffer(GL_ARRAY_BUFFER, vertexBuffer);
            throw e;
        }
        return id[0];
    }

    private void bindGeometry(int buffer, float[] data, boolean cold) {
        if (sprites != null) {
            // Retain the verified companion BE2 for bundle integrity only, never draw it.
            liveMesh = data;
            return;
        }
        glBindBuffer(GL_ARRAY_BUFFER, buffer);
        int[] sizes = {3, 3, 1, 3, 1};
        for (int i = 0, offset = 0; i < sizes.length; ++i) {
            glEnableVertexAttribArray(i);
            glVertexAttribPointer(i, sizes[i], GL_FLOAT, false, 44, offset);
            offset += 4 * sizes[i];
        }
        glUniformMatrix4fv(glGetUniformLocation(program, "vp"), 1, false, data, 0);
        glUniform4fv(glGetUniformLocation(program, "sun"), 1, data, 16);
        ambient = data[20];
        vertexCount = (data.length - PlayerBehavior.vertexStart(data)) / 11;
        if (data != liveMesh) {
            traceState("before");
            boolean retained = behavior.bind(data, cold);
            liveMesh = data;
            traceState(retained ? "retained" : "initial");
        }
        int previous = vertexBuffer;
        vertexBuffer = buffer;
        if (previous != 0) glDeleteBuffers(1, new int[]{previous}, 0);
    }

    private void uploadTexture(int w, int h, int layers, ByteBuffer pixels) {
        bindTexture(prepareTexture(w, h, layers, pixels));
    }

    private int prepareTexture(int w, int h, int layers, ByteBuffer pixels) {
        int[] id = new int[1];
        glActiveTexture(GL_TEXTURE0);
        glGenTextures(1, id, 0);
        glBindTexture(GL_TEXTURE_2D_ARRAY, id[0]);
        glTexParameteri(GL_TEXTURE_2D_ARRAY, GL_TEXTURE_MIN_FILTER, GL_LINEAR);
        glTexParameteri(GL_TEXTURE_2D_ARRAY, GL_TEXTURE_MAG_FILTER, GL_LINEAR);
        glTexParameteri(GL_TEXTURE_2D_ARRAY, GL_TEXTURE_WRAP_S, GL_REPEAT);
        glTexParameteri(GL_TEXTURE_2D_ARRAY, GL_TEXTURE_WRAP_T, GL_REPEAT);
        glTexImage3D(GL_TEXTURE_2D_ARRAY, 0, GL_RGBA8, w, h, layers, 0, GL_RGBA, GL_UNSIGNED_BYTE, pixels);
        try { checkGL(); }
        catch (IllegalStateException e) {
            glDeleteTextures(1, id, 0);
            glBindTexture(GL_TEXTURE_2D_ARRAY, textureId);
            throw e;
        }
        return id[0];
    }

    private void bindTexture(int texture) {
        int previous = textureId;
        textureId = texture;
        if (previous != 0) glDeleteTextures(1, new int[]{previous}, 0);
    }

    private void uploadTexture(UpdateManifest.Texture texture) {
        // Android JNI uses the heap buffer position, skipping the 12-byte header without another copy.
        uploadTexture(texture.width, texture.height, texture.layers, ByteBuffer.wrap(texture.data, 12, texture.data.length - 12));
        liveTexture = texture;
    }

    private int activeSpeed, activeQualityTier = -1, lastRateVersion = -1;
    private int[] cachedQuality;

    // BPQ1 four-tier presentation scaling; simulation ticks stay fixed.
    private void applyQuality(int[] quality) {
        if (view == null || view.getHolder() == null) return;
        int w = view.getWidth(), h = view.getHeight();
        if (w <= 0 || h <= 0) return;
        int percent = quality == null ? 100 : Math.max(50, Math.min(200, quality[2]));
        int rw = Math.max(64, (w * percent) / 100);
        int rh = Math.max(64, (h * percent) / 100);
        view.getHolder().setFixedSize(rw, rh);
    }

    private void applyBundle() {
        BundleStore owner = PlayerUpdate.store;
        if (owner == null) return;
        BundleStore.Release next = owner.next();
        if (next == null || next.index.version <= activeVersion || next == failedUpload) return;
        int buffer = 0, texture = 0;
        long staged = 0;
        int space = 0;
        boolean committed, applied = false;
        try {
            // Acquire (or borrow) a clock before changing anything on screen.
            // A null settings array requests the compiled defaults for BPK1..3.
            if (PlayerConfig.PARTICLES) {
                int[] settings = next.catalog.emitter();
                staged = ParticleBatch.candidate(game.emitter, settings);
                if (staged == 0) throw new IllegalStateException("Emitter preparation failed");
                space = ParticleBatch.space(staged);
                int expected = settings == null ? game.particleMode() : settings[0] == 0 ? 0 : settings[1] + 1;
                if (space != expected) throw new IllegalStateException("Wrong emitter space");
            }
            // Do not modify live vertex pointers, uniforms or ownership until both uploads succeed.
            if (sprites == null) buffer = prepareGeometry(next.mesh);
            UpdateManifest.Texture image = next.texture;
            texture = prepareTexture(image.width, image.height, image.layers, ByteBuffer.wrap(image.data, 12, image.data.length - 12));
            // One GL-thread transaction: no simulation steps while the new speed is provisional.
            if (game != null) {
                game.setSpeed(next.catalog.speed);
                int[] quality = next.catalog.quality();
                if (quality != null) game.quality = quality;
                applied = true;
            }
            committed = owner.commit(next);
        } catch (IOException | IllegalStateException error) {
            if (PlayerConfig.PARTICLES && staged != 0 && staged != game.emitter) ParticleBatch.destroy(staged);
            if (applied) {
                game.setSpeed(activeSpeed);
                game.quality = activeQualityTier < 0 ? null : cachedQuality;
                applyQuality(game.quality);
            }
            glBindTexture(GL_TEXTURE_2D_ARRAY, textureId);
            glBindBuffer(GL_ARRAY_BUFFER, vertexBuffer);
            if (texture != 0) glDeleteTextures(1, new int[]{texture}, 0);
            if (buffer != 0) glDeleteBuffers(1, new int[]{buffer}, 0);
            owner.reject(next);
            failedUpload = next;
            Log.w(TAG, "BE4 preparation failed; keeping v" + activeVersion, error);
            PlayerLog.warn(PlayerLog.Event.GPU_REJECTED,4);
            return;
        }
        failedUpload = null;
        if (PlayerConfig.PARTICLES) {
            long previous = game.emitter;
            game.emitter = staged;
            game.particleSpace = space;
            if (previous != staged) ParticleBatch.destroy(previous);
            if (PlayerConfig.DEVELOPMENT)
                ((ParticleProbe)particles).activated(game,next.index.version,previous == staged);
        }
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
            Log.i(TAG, "BE4 quality v" + activeVersion + " tier=" + activeQualityTier +
                    " mask=" + cachedQuality[1] + " scale=" + cachedQuality[2] + " gi=" + cachedQuality[8]);
        }
        if (game != null && PlayerConfig.DEVELOPMENT) {
            Log.i(TAG, "Wang tuning v" + activeVersion + " speed=" + activeSpeed + " " + game.state());
        }
        if (committed) PlayerUpdate.pruneCommittedChunks(owner);
        Log.i(TAG, "BE4 active v" + activeVersion + " triangles=" + vertexCount / 3 + " tint=" + bundleColor +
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
            Log.i(TAG, "BE3 active version=" + textureVersion + " size=" + next.width + "x" + next.height +
                    " frame=" + frame + " scene=" + activeVersion + " tint=" + PlayerUpdate.color + " layers=" + next.layers);
        } catch (IllegalStateException e) {
            rejectedTextureVersion = next.version;
            PlayerLog.warn(PlayerLog.Event.GPU_REJECTED,3);
            Log.w(TAG, "BE3 upload failed; keeping GPU texture v" + textureVersion, e);
        }
    }

    private void applyScene() {
        PlayerUpdate.Scene next = PlayerUpdate.scene;
        if (next == null || next.version <= activeVersion || next.version == rejectedVersion) return;
        try {
            bindGeometry(sprites == null ? prepareGeometry(next.data) : 0, next.data, next.restored);
            activeVersion = next.version;
            PlayerLog.info(PlayerLog.Event.MESH_ACTIVE,activeVersion);
            Log.i(TAG, "BE2 active version=" + activeVersion + " triangles=" + vertexCount / 3 + " frame=" + frame);
        } catch (IllegalStateException e) {
            rejectedVersion = next.version;
            PlayerLog.warn(PlayerLog.Event.GPU_REJECTED,2);
            Log.w(TAG, "BE2 upload failed; keeping GPU scene v" + activeVersion, e);
        }
    }

    @Override public void onSurfaceChanged(GL10 ignored, int w, int h) {
        width = w;
        height = h;
        glViewport(0, 0, w, h);
        if (PlayerConfig.POST) {
            ((PostPass)post).resize(w,h);
            checkGL();
        }
        if (sprites != null) sprites.resize(w,h);
        else if (game != null) glUniform1f(fitLocation, h > w ? (float)w / h : 1f);
    }

    @Override public void onDrawFrame(GL10 ignored) {
        long cpu = android.os.Debug.threadCpuTimeNanos();
        long now = System.nanoTime();
        if (frame == 0) started = now;
        long gameElapsed = last == 0 || updates.recovering() ? 0 : now - last;
        if (last != 0 && particleSample < 0) {
            if (behavior.active()) {
                int previous = behavior.id();
                behavior.advance(now - last);
                if (behavior.id() != previous) traceState("timer");
            } else if (!paused) elapsed += Math.min(now - last, 100_000_000L);
        }
        last = now;
        if (PlayerConfig.BUNDLE_MODE) applyBundle();
        else {
            applyScene();
            applyTexture();
            UpdateManifest.Bank next = PlayerUpdate.audio;
            if (next != null && next != bank) {
                bank = next;
                PlayerLog.info(PlayerLog.Event.AUDIO_ACTIVE,bank.version);
                Log.i(TAG, "BE5 active version=" + bank.version + " cues=" + bank.ids.length + " frame=" + frame);
            }
        }
        if (game != null) {
            int before = (int)game.poses[0];
            if (PlayerConfig.PLAYER_POSITION_HUD && gameplayPaused) game.pauseFrame();
            else if (PlayerConfig.PARTICLES && PlayerConfig.DEVELOPMENT && particleSample >= 0)
                ParticleProbe.step(game,particleSample);
            else game.advance(gameElapsed);
            if (PlayerConfig.DEVELOPMENT && sprites != null && game.ticks > 0 && game.buttons == 0 &&
                    game.poses[2] == 0 && (activeVersion != lastRateVersion || frame % 60 == 0)) {
                Log.i(TAG, "Wang rate v" + activeVersion + " speed=" + activeSpeed + " before=" + before +
                        " steps=" + game.ticks + " after=" + (int)game.poses[0] + " frame=" + frame);
                lastRateVersion = activeVersion;
            }
            if (sprites == null) glUniform4fv(posesLocation, 17, game.poses, 0);
            controls.update(game.poses);
            int status = sprites == null ? -1 : (int)game.poses[2];
            if ((probe != null || PlayerConfig.DEVELOPMENT) &&
                    (game.buttons != game.lastButtons || activeVersion != lastVersion || frame == 0 || status != lastStatus)) {
                Log.i(TAG,"Wang game v" + activeVersion + " " + game.state() + " frame=" + frame);
            }
            lastVersion = activeVersion;
            lastStatus = status;
        }
        if (sprites != null) {
            int count = sprites.draw(game,width,height);
            if ((probe != null || PlayerConfig.DEVELOPMENT) && (frame == 0 || frame == 24 || frame == 119)) {
                checkGL();
                Log.i(TAG, "Wang GPU sprite instances=" + count + " draws=1 size=" + width + "x" + height +
                        " frame=" + frame + " " + game.state());
            }
        } else {
            int color = PlayerConfig.BUNDLE_MODE ? bundleColor : PlayerUpdate.color;
            boolean running = behavior.active();
            float angle = running ? (float)Math.toRadians(behavior.phase()) : yaw(elapsed / 1_000_000L);
            if (running && behavior.rgb() >= 0) color = behavior.rgb();
            glUniform1f(liftLocation, running ? behavior.lift() / 1000f : 0f);
            glUniform4f(frameLocation, ambient, (float)height / width, angle, color);
            glClear(GL_COLOR_BUFFER_BIT | GL_DEPTH_BUFFER_BIT);
            glDrawArrays(GL_TRIANGLES, 0, vertexCount);
        }
        if (PlayerConfig.PARTICLES) {
            if (PlayerConfig.DEVELOPMENT)
                ((ParticleProbe)particles).present(game,liveMesh,width,height,program,particleSample,frame);
            else ((ParticleBatch)particles).render(game,liveMesh,width,height,program);
            if (PlayerConfig.DEVELOPMENT && particleSample >= 0 && ++particleSample == 18) {
                particleSample = -1;
                last = 0; // Exclude synchronous readback time from the next simulation tick.
            }
        }
        if (PlayerConfig.POST) ((PostPass)post).draw(program);
        if (probe != null && (frame == 0 || frame == 24)) {
            int size = Math.min(256, Math.min(width, height) / 2);
            probe.clear();
            int center = game == null ? width * 2 / 5 : width / 2;
            glReadPixels(center - size / 2, height / 2 - size / 2,
                    size, size, GL_RGBA, GL_UNSIGNED_BYTE, probe);
            checkGL();
            probe.limit(size * size * 4);
            Log.i(TAG, "Wang AOT tick=" + frame + " frame=" + Integer.toHexString(probe.hashCode()));
        }
        cpuTotal += android.os.Debug.threadCpuTimeNanos() - cpu;
        if (++frame == 120 || frame % 1800 == 0) {
            checkGL();
            Log.i(TAG, "frames=" + frame + " avgCpuUs=" + cpuTotal / frame / 1000 +
                    " avgFrameUs=" + (now - started) / (frame - 1) / 1000 + " intervalMs=" +
                    (now - started) / 1_000_000 + " size=" + width + "x" + height);
        }
    }

    private static void checkGL() {
        int error = glGetError();
        if (error != GL_NO_ERROR) throw new IllegalStateException("GLES error " + Integer.toHexString(error));
    }
}
