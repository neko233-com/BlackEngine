#version 450
layout(location=0) in vec4 color;
layout(location=1) in vec2 uv;
layout(location=2) flat in uint layer;
layout(location=0) out vec4 pixel;
layout(std430,binding=0) readonly buffer Detail { uint w,h,layers,texels[]; };
vec4 sampleAt(uvec2 p){
    return unpackUnorm4x8(texels[((layer-1u)*h+p.y%h)*w+p.x%w]);
}
void main(){
    pixel=color;
    if(layer==0u || layer>layers) return;
    vec2 t=fract(uv)*vec2(w,h)-0.5;
    uvec2 a=uvec2(ivec2(floor(t))+ivec2(w,h));
    vec2 f=fract(t);
    vec4 d=mix(mix(sampleAt(a),sampleAt(a+uvec2(1,0)),f.x),
               mix(sampleAt(a+uvec2(0,1)),sampleAt(a+uvec2(1,1)),f.x),f.y);
    pixel.rgb*=mix(vec3(1),d.rgb,d.a);
}
