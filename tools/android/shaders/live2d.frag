#version 450
layout(set=0,binding=1) uniform sampler2D atlas;
layout(location=0) in vec4 uv;
layout(location=1) flat in vec3 mult;
layout(location=2) flat in vec3 addColor;
layout(location=0) out vec4 rgba;
void main(){
    vec4 c=texture(atlas,uv.xy);
    float alpha=c.a*uv.z;
    if(alpha< (uv.w>0.?.5:.004))discard;
    vec3 rgb=c.rgb*mult;rgb+=addColor*(1.-rgb);
    rgba=vec4(alpha*rgb,alpha);
}
