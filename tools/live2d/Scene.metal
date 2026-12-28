
struct LiveVertex { float4 position, uv, multiply, screen; };
struct LiveVarying { float4 position [[position]]; float4 uv; float3 mult; float3 screen; };
vertex LiveVarying liveVertex(uint index [[vertex_id]],const device LiveVertex *vertices [[buffer(0)]],
                              constant Frame &f [[buffer(1)]]){
    LiveVertex v=vertices[index];
    float4 p=float4(v.position.xyz,1);
    if(v.position.w>0){
        p=f.vp*float4(yaw(p.xyz,f.poses[0].x),1);
        p.x*=f.state.y;p.xy*=f.action.y;p.z=(p.z+p.w)*0.5f;
    }
    return LiveVarying{p,v.uv,v.multiply.rgb,v.screen.rgb};
}
fragment float4 liveFragment(LiveVarying v [[stage_in]],texture2d<float> atlas [[texture(0)]]){
    constexpr sampler linearSampler(coord::normalized,address::clamp_to_edge,filter::linear,mip_filter::linear);
    float4 c=atlas.sample(linearSampler,v.uv.xy);
    float alpha=c.a*v.uv.z;
    if(alpha<(v.uv.w>0?0.5f:0.004f))discard_fragment();
    float3 rgb=c.rgb*v.mult;rgb+=v.screen*(1-rgb);
    return float4(rgb*alpha,alpha);
}
