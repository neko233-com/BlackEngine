#version 450
#include "frame.glsl"
layout(location=0) in vec4 position;
layout(location=1) in vec4 textureData;
layout(location=2) in vec4 multiply;
layout(location=3) in vec4 screen;
layout(location=0) out vec4 uv;
layout(location=1) flat out vec3 mult;
layout(location=2) flat out vec3 addColor;
void main(){
    vec4 p=vec4(position.xyz,1.);
    if(position.w>0.){
        float c=cos(poses[0].x),s=sin(poses[0].x);
        p.xz=mat2(c,-s,s,c)*p.xz;
        p=vp*p;p.x*=frame.y;
        if(options.y>0.)p.xy*=options.y;
        p.z=(p.z+p.w)*.5;
    }
    p.y=-p.y;gl_Position=p;
    uv=textureData;mult=multiply.rgb;addColor=screen.rgb;
}
