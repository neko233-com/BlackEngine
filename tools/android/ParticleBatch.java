package com.blackengine.player;

import java.nio.ByteBuffer;
import java.nio.ByteOrder;
import static android.opengl.GLES30.*;

/** EGL-local particle resources. The longer-lived Wang emitter belongs to PlayerGame. */
class ParticleBatch {
    static native int mode(long game);
    static native long create(long game);
    static native long candidate(long fx, int[] settings);
    static native int space(long fx);
    static native void destroy(long fx);
    static native boolean advance(long fx, int ticks, int buttons, int speed, float frame);
    static native int draw(long fx, float[] vp, int width, int height, float yaw, ByteBuffer output);
    static native long tick(long fx);
    static native long hash(long fx);

    private static final int STRIDE = 8 * Float.BYTES, MAX = 4096;
    private final ByteBuffer data = ByteBuffer.allocateDirect(MAX * STRIDE).order(ByteOrder.nativeOrder());
    private final float[] vp = new float[16];
    private final int[] binding = new int[1];
    private final int vao, buffer, program;

    // Same clip-space half extents, RGB24, opacity and radial falloff as WGL.
    private static final String VS = "#version 300 es\n" +
            "precision highp float;\nprecision highp int;\n" +
            "layout(location=0) in vec4 centerClip;\nlayout(location=1) in vec4 style;\n" +
            "out vec2 corner;\nflat out vec4 tint;\n" +
            "void main() {\n" +
            "  corner=vec2(gl_VertexID & 1, gl_VertexID >> 1)*2.0-1.0;\n" +
            "  gl_Position=centerClip+vec4(corner*style.xy,0.0,0.0);\n" +
            "  uint rgb=uint(style.z);\n" +
            "  tint=vec4(vec3(rgb>>16u,(rgb>>8u)&255u,rgb&255u)/255.0,style.w);\n" +
            "}\n";
    private static final String FS = "#version 300 es\n" +
            "precision highp float;\nin vec2 corner;\nflat in vec4 tint;\nout vec4 color;\n" +
            "void main() { color=vec4(tint.rgb,tint.a*max(0.0,1.0-dot(corner,corner))); }\n";

    private int shader(int kind, String source) {
        int id = glCreateShader(kind);
        glShaderSource(id,source);
        glCompileShader(id);
        glGetShaderiv(id,GL_COMPILE_STATUS,binding,0);
        if (binding[0] == 0) throw new IllegalStateException(glGetShaderInfoLog(id));
        return id;
    }

    ParticleBatch() {
        int vertex = shader(GL_VERTEX_SHADER,VS), fragment = shader(GL_FRAGMENT_SHADER,FS);
        program = glCreateProgram();
        glAttachShader(program,vertex);
        glAttachShader(program,fragment);
        glLinkProgram(program);
        glDeleteShader(vertex);
        glDeleteShader(fragment);
        glGetProgramiv(program,GL_LINK_STATUS,binding,0);
        if (binding[0] == 0) throw new IllegalStateException(glGetProgramInfoLog(program));
        glGenVertexArrays(1,binding,0);
        vao = binding[0];
        glGenBuffers(1,binding,0);
        buffer = binding[0];
        if (vao == 0 || buffer == 0) throw new IllegalStateException("Missing particle buffers");
        glGetIntegerv(GL_ARRAY_BUFFER_BINDING,binding,0);
        glBindVertexArray(vao);
        glBindBuffer(GL_ARRAY_BUFFER,buffer);
        glBufferData(GL_ARRAY_BUFFER,data.capacity(),null,GL_STREAM_DRAW);
        for (int i=0;i<2;i++) {
            glEnableVertexAttribArray(i);
            glVertexAttribPointer(i,4,GL_FLOAT,false,STRIDE,i*16);
            glVertexAttribDivisor(i,1);
        }
        glBindVertexArray(0);
        glBindBuffer(GL_ARRAY_BUFFER,binding[0]);
    }

    final int render(PlayerGame game, float[] mesh, int w, int h, int scene) {
        if (game.particleSpace == 0) return 0;
        boolean canvas = game.particleSpace == 2;
        if (!canvas) System.arraycopy(mesh,0,vp,0,16);
        int count = draw(game.emitter,vp,w,h,game.poses[0],data);
        if (count < 0 || count > MAX) throw new IllegalStateException("Invalid particle stream");
        if (count == 0) return 0;
        glGetIntegerv(GL_ARRAY_BUFFER_BINDING,binding,0);
        glUseProgram(program);
        glBindVertexArray(vao);
        glBindBuffer(GL_ARRAY_BUFFER,buffer);
        glBufferSubData(GL_ARRAY_BUFFER,0,count*STRIDE,data);
        glDisable(GL_CULL_FACE);
        glDepthMask(false);
        glDepthFunc(GL_LEQUAL);
        if (canvas) glDisable(GL_DEPTH_TEST); else glEnable(GL_DEPTH_TEST);
        glEnable(GL_BLEND);
        glBlendFuncSeparate(GL_SRC_ALPHA,GL_ONE_MINUS_SRC_ALPHA,GL_ONE,GL_ONE_MINUS_SRC_ALPHA);
        glDrawArraysInstanced(GL_TRIANGLE_STRIP,0,4,count);
        // Both scene pipelines own VAO zero. Restore their exact state
        // before a resize, resource swap or uniform update can occur.
        glBindVertexArray(0);
        glBindBuffer(GL_ARRAY_BUFFER,binding[0]);
        glUseProgram(scene);
        glDepthMask(true);
        glDepthFunc(GL_LESS);
        if (!PlayerConfig.SPRITES) {
            glEnable(GL_DEPTH_TEST);
            glEnable(GL_CULL_FACE);
            glDisable(GL_BLEND);
            glBlendFunc(GL_ONE,GL_ZERO);
        }
        return count;
    }
}
