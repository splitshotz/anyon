#version 440
// One direction of a blur over 6 pixels to either side
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 stride; // from one pixel to the next
};
layout(binding = 1) uniform sampler2D from;
void main() {
    vec4 all = vec4(0.0);
    float weights = 0.0;
    for (int i = -6; i <= 6; i++) {
        float w = exp(-float(i * i) / 10.0);
        all += texture(from, qt_TexCoord0 + stride * float(i)) * w;
        weights += w;
    }
    fragColor = all / weights * qt_Opacity;
}
