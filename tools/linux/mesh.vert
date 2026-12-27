#version 450

layout(location = 0) in vec4 clipPosition;
layout(location = 1) in vec4 rgba;
layout(location = 0) out vec4 color;

void main() {
    gl_Position = clipPosition;
    color = rgba;
}
