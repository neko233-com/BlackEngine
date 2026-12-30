#include <metal_stdlib>
using namespace metal;
// Exact bounded Q8 sampling from the existing CPU picture policy. No
// hardware sampler/filter or floating blending for image interpolation.
inline uint sampleQ8(uint at,uint src,uint dst) {
    if(src==dst)return at*256u;
    const int q=int(((2u*at+1u)*src*128u+dst/2u)/dst)-128;
    return uint(clamp(q,0,int((src-1u)*256u)));
}
kernel void imageScaled(texture2d<float,access::read> previous [[texture(0)]],
    texture2d<float,access::write> next [[texture(1)]],
    texture2d<uint,access::read> source [[texture(2)]],
    constant uint4 &bounds [[buffer(0)]],
    constant uint2 &destinationOffset [[buffer(1)]],
    constant uint2 &fullSize [[buffer(2)]],
    uint2 gid [[thread_position_in_grid]]) {
    if(gid.x>=next.get_width()||gid.y>=next.get_height())return;
    uint4 dst=uint4(round(clamp(previous.read(gid),0.0f,1.0f)*255.0f));
    if(gid.x>=bounds.x&&gid.y>=bounds.y&&gid.x<bounds.z&&gid.y<bounds.w) {
        const uint2 at=gid-bounds.xy+destinationOffset;
        const uint w=source.get_width(),h=source.get_height();
        const uint u=sampleQ8(at.x,w,fullSize.x),v=sampleQ8(at.y,h,fullSize.y);
        const uint x=u/256u,y=v/256u,dx=u%256u,dy=v%256u;
        const uint4 tl=source.read(uint2(x,y));
        if(dx==0u&&dy==0u) {
            const uint a=tl.a;
            if(a!=0u){dst.rgb=(tl.rgb*a+dst.rgb*(255u-a))/255u;dst.a=255u;}
        }else{
            const uint xx=min(w-1u,x+1u),yy=min(h-1u,y+1u);
            const uint4 tr=source.read(uint2(xx,y)),bl=source.read(uint2(x,yy)),br=source.read(uint2(xx,yy));
            const uint a=(256u-dx)*(256u-dy)*tl.a,b=dx*(256u-dy)*tr.a;
            const uint c=(256u-dx)*dy*bl.a,d=dx*dy*br.a,sum=a+b+c+d;
            if(sum!=0u) {
                // sum <= 65536*255. Combined channel numerator including
                // rounding <= 16711680*255+8355840 < 2^32.
                const uint3 color=a*tl.rgb+b*tr.rgb+c*bl.rgb+d*br.rgb;
                dst.rgb=(color+(16711680u-sum)*dst.rgb+8355840u)/16711680u;dst.a=255u;
            }
        }
    }
    next.write(float4(dst)/255.0f,gid);
}
