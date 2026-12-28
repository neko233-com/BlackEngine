#include "WangEmbed.h"
#include "GeometryPages.h"
#include <stdint.h>
int32_t BEPrepare(void);
int32_t BEGameEnabled(void);
void *BEGameCreate(void);
void BEGameDestroy(void *game);
int32_t BEGameSpeed(void *game, int32_t speed);
int32_t BEGameFrame(void *game, int32_t ticks, int32_t buttons, float *out68);
int32_t BESpritesEnabled(void);
int32_t BEGameSprites(void *game, int32_t width, int32_t height, float *out8192);
int32_t BEGameTexts(void *game, int32_t width, int32_t height, float *out, int32_t capacity);
int32_t BEGameLayout(void *game, int32_t top, int32_t bottom, int32_t left, int32_t right, int32_t capLeft, int32_t capTop, int32_t capRight, int32_t capBottom);
float *BEGeometry(int32_t *count);
void BEFree(float *ptr);
float BEYaw(void *game, int64_t elapsed);
int64_t BEStep(void *game, int64_t cursor, int64_t ticks, int64_t event, int64_t after,
               int64_t next, int64_t primary, int64_t secondary, int64_t speed);
