// std140 offsets in bytes: 0, 64, 80, 96, 368, 384. Total size 400 bytes.
layout(set=0, binding=0, std140) uniform PlayerFrame {
    mat4 vp;
    vec4 sun;
    vec4 frame;     // ambient, inverse aspect, yaw, tint
    vec4 poses[17]; // camera yaw, then 16 actor transforms
    vec4 options;   // lift, game fit, viewport width, viewport height
    vec4 bounce;    // packed RGB24 probe in x
};
