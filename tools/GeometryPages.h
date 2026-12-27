// Full-detail pages over the decoded 11-float vertex stream. Shared by the
// Metal, Vulkan and D3D12 hosts. Page order is also the depth tie-break order.
#ifndef BE_GEOMETRY_PAGES_H
#define BE_GEOMETRY_PAGES_H
#include <math.h>
#include <stdint.h>
enum { BE_PAGE_TRIANGLES = 2048, BE_PAGE_VERTICES = 6144, BE_PAGE_GRACE = 60 };
typedef struct {
    float x, y, z, radius;
    float px, pz;
    int actor, spin;
    uint32_t count;
} BeGeometryPage;

static inline BeGeometryPage beGeometryPage(const float *v, uint32_t vertices) {
    float lo[3]={v[0],v[1],v[2]}, hi[3]={v[0],v[1],v[2]};
    const int code=(int)v[10];
    BeGeometryPage p={0,0,0,0,v[7],v[9],code>>10,code&1,vertices};
    float scale=1;
    for (uint32_t i=0;i<vertices;i++,v+=11) {
        const int key=(int)v[10];
        // Pages spanning distinct animated transforms stay visible. Static
        // triangles with different pivots still share one world-space bound.
        if ((key>>10)!=p.actor || (key&1)!=p.spin ||
            ((p.spin || p.actor) && (p.px!=v[7] || p.pz!=v[9]))) p.actor=-1;
        for(int k=0;k<3;k++) {
            lo[k]=fminf(lo[k],v[k]);
            hi[k]=fmaxf(hi[k],v[k]);
            scale=fmaxf(scale,fabsf(v[k+7]));
        }
    }
    p.x=(lo[0]+hi[0])*0.5f; p.y=(lo[1]+hi[1])*0.5f; p.z=(lo[2]+hi[2])*0.5f;
    float dx=hi[0]-lo[0],dy=hi[1]-lo[1],dz=hi[2]-lo[2];
    p.radius=0.5f*sqrtf(dx*dx+dy*dy+dz*dz)+0.00001f*(scale+fabsf(p.x)+fabsf(p.y)+fabsf(p.z));
    return p;
}

// Position and animation follow the vertex shader. Test all six homogeneous
// clip planes before the API's depth remap. Never divide by a near-zero w.
static inline int bePageVisible(BeGeometryPage p, const float *vp, const float *poses,
                                float aspect, float fit, float yaw, float lift) {
    if(p.actor<0 || p.actor>16) return 1;
    float x=p.x,y=p.y,z=p.z;
    if(p.spin || p.actor) {
        const float *pose=poses+4*p.actor;
        if(p.actor && pose[3]==100.f) return 0;
        float a=(p.spin?yaw:0)+(p.actor?pose[3]:0);
        float c=cosf(a),s=sinf(a),u=x-p.px,w=z-p.pz;
        x=c*u+s*w+p.px; z=c*w-s*u+p.pz;
        if(p.spin) y+=lift;
        if(p.actor) { x+=pose[0]; y+=pose[1]; z+=pose[2]; }
    }
    float c=cosf(poses[0]),s=sinf(poses[0]),wx=c*x+s*z,wz=c*z-s*x;
    float r=p.radius+0.00001f*(fabsf(x)+fabsf(y)+fabsf(z)+1);
    if(fit<=0) fit=1;
    for(int axis=0;axis<3;axis++) {
        float f=axis==0?aspect*fit:(axis==1?fit:1);
        for(int side=-1;side<=1;side+=2) {
            float a=vp[3]+side*f*vp[axis],b=vp[7]+side*f*vp[axis+4];
            float d=vp[11]+side*f*vp[axis+8],e=vp[15]+side*f*vp[axis+12];
            float dot=a*wx+b*y+d*wz+e;
            if(dot < -0.00001f && dot*dot>r*r*(a*a+b*b+d*d)) return 0;
        }
    }
    return 1;
}
#endif
