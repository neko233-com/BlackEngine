package com.blackengine.player;

import java.nio.ByteBuffer;
import java.nio.ByteOrder;
import static android.opengl.GLES30.*;

/** Project-ordered 2D quad instances. No Java sprite list, CPU rasterization or HUD. */
final class SpriteBatch {
    private static final int STRIDE = 8 * Float.BYTES;
    private final ByteBuffer batch = ByteBuffer.allocateDirect(1024 * STRIDE).order(ByteOrder.nativeOrder());
    private int buffer, viewport;

    void open(int program) {
        viewport = glGetUniformLocation(program, "viewport");
        if (viewport < 0) throw new IllegalStateException("Sprite viewport not linked");
        int[] id = new int[1];
        glGenBuffers(1, id, 0);
        buffer = id[0];
        glBindBuffer(GL_ARRAY_BUFFER, buffer);
        glBufferData(GL_ARRAY_BUFFER, batch.capacity(), null, GL_STREAM_DRAW);
        for (int i=0;i<2;i++) {
            glEnableVertexAttribArray(i);
            glVertexAttribPointer(i, 4, GL_FLOAT, false, STRIDE, i * 16);
            glVertexAttribDivisor(i, 1);
        }
        glDisable(GL_DEPTH_TEST);
        glDisable(GL_CULL_FACE);
        glEnable(GL_BLEND);
        glBlendFuncSeparate(GL_SRC_ALPHA, GL_ONE_MINUS_SRC_ALPHA, GL_ONE, GL_ONE_MINUS_SRC_ALPHA);
    }

    void resize(int width, int height) { glUniform2f(viewport, width, height); }

    int draw(PlayerGame game, int width, int height) {
        int count = game.sprites(width, height, batch);
        glBindBuffer(GL_ARRAY_BUFFER, buffer);
        glBufferSubData(GL_ARRAY_BUFFER, 0, count * STRIDE, batch);
        glClear(GL_COLOR_BUFFER_BIT);
        glDrawArraysInstanced(GL_TRIANGLES, 0, 6, count);
        return count;
    }
}
