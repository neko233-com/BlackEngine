package com.blackengine.player;

import static android.opengl.GLES30.*;

/** One EGL context owns these objects. Recreate all three on surface creation. */
final class PostPass {
    private final int program, vao, texture;
    private int width, height;

    PostPass(int program) {
        this.program = program;
        int[] id = new int[1];
        glGenVertexArrays(1,id,0);
        vao = id[0];
        glGenTextures(1,id,0);
        texture = id[0];
        if (vao == 0 || texture == 0) throw new IllegalStateException("Missing post resources");
        glActiveTexture(GL_TEXTURE0);
        glBindTexture(GL_TEXTURE_2D,texture);
        glTexParameteri(GL_TEXTURE_2D,GL_TEXTURE_MIN_FILTER,GL_NEAREST);
        glTexParameteri(GL_TEXTURE_2D,GL_TEXTURE_MAG_FILTER,GL_NEAREST);
        glTexParameteri(GL_TEXTURE_2D,GL_TEXTURE_WRAP_S,GL_CLAMP_TO_EDGE);
        glTexParameteri(GL_TEXTURE_2D,GL_TEXTURE_WRAP_T,GL_CLAMP_TO_EDGE);
        glBindTexture(GL_TEXTURE_2D,0);
    }

    void resize(int w, int h) {
        if (w <= 0 || h <= 0) throw new IllegalStateException("Invalid post surface size");
        if (w == width && h == height) return;
        glBindTexture(GL_TEXTURE_2D,texture);
        glTexImage2D(GL_TEXTURE_2D,0,GL_RGBA8,w,h,0,GL_RGBA,GL_UNSIGNED_BYTE,null);
        glBindTexture(GL_TEXTURE_2D,0);
        width = w;
        height = h;
    }

    void draw(int scene) {
        // Unit 0 is shared but the scene uses GL_TEXTURE_2D_ARRAY. Copy the
        // composited back buffer on GPU, leaving depth and scene bindings intact.
        glBindTexture(GL_TEXTURE_2D,texture);
        glCopyTexSubImage2D(GL_TEXTURE_2D,0,0,0,0,0,width,height);
        glUseProgram(program);
        glBindVertexArray(vao);
        glDisable(GL_DITHER);
        if (PlayerConfig.SPRITES) glDisable(GL_BLEND);
        else {
            glDisable(GL_DEPTH_TEST);
            glDisable(GL_CULL_FACE);
        }
        glDrawArrays(GL_TRIANGLES,0,3);
        if (PlayerConfig.SPRITES) glEnable(GL_BLEND);
        else {
            glEnable(GL_DEPTH_TEST);
            glEnable(GL_CULL_FACE);
        }
        glEnable(GL_DITHER);
        glBindVertexArray(0);
        glUseProgram(scene);
        glBindTexture(GL_TEXTURE_2D,0);
    }
}
