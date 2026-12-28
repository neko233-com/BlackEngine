#pragma once
#include <stdint.h>
#include <stddef.h>
#ifdef __cplusplus
extern "C" {
#endif
typedef struct BEStage BEStage;
typedef struct {
    int first,count,sheet,blend,clip,reference,cut,world;
} BEDraw;
// Texture addresses borrow the snapshot until the initial GPU upload.
BEStage *be_stage_open(const uint8_t *bytes,size_t size);
void be_stage_close(BEStage *stage);
int be_sheet_count(const BEStage *stage);
const uint8_t *be_sheet(const BEStage *stage,int index,int *w,int *h);
int be_prepare(BEStage *stage,int w,int h,const float *values,int count,int sprites,const float *vp,float yaw);
const BEDraw *be_draws(const BEStage *stage);
const void *be_vertices(const BEStage *stage);
int be_vertex_bytes(const BEStage *stage);
#ifdef __cplusplus
}
#endif
