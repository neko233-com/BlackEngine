#pragma once
#include <stdint.h>
#include <stddef.h>
#ifdef __cplusplus
extern "C" {
#endif
typedef struct BEAvatar BEAvatar;
BEAvatar *be_avatar_open(const uint8_t *data, size_t length);
int be_avatar_draw(BEAvatar *view, int width, int height, const float *packet, int count);
void be_avatar_close(BEAvatar *view, int deleteGpu);
#ifdef __cplusplus
}
#endif
