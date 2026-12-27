#version 450
// Packed 11-float BE2 vertices, or clip position + color for the WSI probe.
layout(location=0) in vec4 a;
layout(location=1) in vec4 b;
layout(location=2) in vec3 detail;
layout(location=0) out vec4 color;
layout(location=1) out vec2 uv;
layout(location=2) flat out uint layer;
layout(push_constant) uniform Page {
    mat4 vp;
    vec4 translation;
    vec4 rotation;
    vec4 sun;
    vec4 frame;
};
void main(){
    if(translation.w==0.0){
        gl_Position=a;
        color=b;
        uv=vec2(0);
        layer=0u;
        return;
    }
    vec3 p=a.xyz, n=vec3(a.w,b.xy);
    vec3 local=p-vec3(b.w,detail.xy), axis=abs(n);
    uv=axis.x>=max(axis.y,axis.z)?local.zy:(axis.y>=axis.z?local.xz:local.xy);
    uint code=uint(detail.z)&1023u;
    layer=code==1u?1u:(code>=256u?(code-256u)/4u:0u);
    float c=rotation.x,s=rotation.y;
    vec3 world=vec3(c*p.x+s*p.z,p.y,c*p.z-s*p.x)+translation.xyz;
    gl_Position=vp*vec4(world,1.0);
    gl_Position.xy*=frame.xy;
    gl_Position.z=(gl_Position.z+gl_Position.w)*0.5;
    c=rotation.z; s=rotation.w;
    vec3 normal=vec3(c*n.x+s*n.z,n.y,c*n.z-s*n.x);
    uint gi=uint(frame.w), rgb=uint(b.z);
    vec3 bounce=vec3(gi>>16,(gi>>8)&255u,gi&255u)*(0.125/255.0);
    vec3 base=vec3(rgb>>16,(rgb>>8)&255u,rgb&255u)/255.0;
    float direct=frame.z+max(0.0,dot(normal,-sun.xyz))*sun.w;
    color=vec4(base*clamp(direct+bounce,0.0,1.0),1.0);
}
