#version 440
// What scrolls under the tool bar dissolves: blurred, and paler the higher it is
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float share;  // of the picture's height
    vec4 base;
};
layout(binding = 1) uniform sampler2D soft;
void main() {
    vec4 c = texture(soft, vec2(qt_TexCoord0.x, qt_TexCoord0.y * share));
    vec3 colour = mix(c.rgb + (1.0 - c.a) * base.rgb, base.rgb, 0.78);
    float a = (1.0 - smoothstep(0.5, 1.0, qt_TexCoord0.y));
    fragColor = vec4(colour, 1.0) * a * qt_Opacity;
}
