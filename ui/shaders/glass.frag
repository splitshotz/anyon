#version 440
// Liquid Glass over the window's own content: the rim folds back what lies deeper inside, the body is a mix of the sharp picture
// and a wide blur of it, brightness is compressed so that labels stay readable, light catches the edge from above and below.
// All lengths are points. The constants are measurements of the system material that others have published.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float radius;
    float margin;   // room around the shape for its shadow
    float pixel;    // points in a pixel
    vec4 place;     // the shape in the picture: x, y, width, height
    vec2 size;      // the shape itself, before it is scaled
    vec2 stage;     // the picture
    vec4 base;      // the colour where the picture has none
    float dark;
    float large;    // menus, sheets and side bars: a deeper shadow and more diffusion
    float presence; // 0 to 1: the glass comes into being by bending more
    float fill;     // the share of the blur in the body
    float glow;     // light of a press
    float mirror;   // left of this the picture shows what is right of it, mirrored
};
layout(binding = 1) uniform sampler2D sharp;
layout(binding = 2) uniform sampler2D soft;
layout(binding = 3) uniform sampler2D wash;

float luma(vec3 c) { return dot(c, vec3(0.2126, 0.7152, 0.0722)); }
float sat(float x) { return clamp(x, 0.0, 1.0); }
float circ(float t) { float u = 1.0 - sat(t); return 1.0 - sqrt(max(1.0 - u * u, 0.0)); }

// Distance to the outline and the direction away from it. Capsules end in circles, larger shapes have continuous corners.
vec3 outline(vec2 p, vec2 h, float r) {
    float m = min(h.x, h.y);
    r = max(min(r, m), 0.01);
    float cont = sat((m - r) / (0.35 * r)), e = mix(2.0, 2.6, cont), R = min(r * mix(1.0, 1.25, cont), m);
    vec2 s = vec2(p.x < 0.0 ? -1.0 : 1.0, p.y < 0.0 ? -1.0 : 1.0), q = abs(p) - h + R;
    if (q.x > 0.0 && q.y > 0.0) {
        float f = pow(pow(q.x, e) + pow(q.y, e), 1.0 / e);
        vec2 g = pow(q / max(f, 0.001), vec2(e - 1.0));
        float l = max(length(g), 0.001);
        return vec3((f - R) / l, s * g / l);
    }
    return q.x > q.y ? vec3(q.x - R, s.x, 0.0) : vec3(q.y - R, 0.0, s.y);
}

vec2 spot(vec2 p) {
    vec2 at = place.xy + (p / size + 0.5) * place.zw;
    if (at.x < mirror) at.x = 2.0 * mirror - at.x;
    return clamp(at, vec2(0.5), stage - 0.5) / stage;
}
vec3 filled(vec4 c) { return c.rgb + (1.0 - c.a) * base.rgb; }
vec3 page(vec2 p) { vec2 at = spot(p); return filled(mix(texture(sharp, at), texture(soft, at), large)); }
vec3 diffuse(vec2 p) { vec2 at = spot(p); return filled(mix(texture(soft, at), texture(wash, at), large)); }

float keyFill(float s, float height, float spread, float bias, float curve, float k) {
    float t = sat(s / height);
    float w = mix(t < 1.0 ? 1.0 : 0.0, 1.0 - t, curve) * sat(s / pixel + 0.5) * sat((k - spread) / (1.0 - spread));
    return w / (1.0 + (1.0 - w) * bias);
}

vec3 face(vec3 c, float offset, float gain) {
    vec3 l = vec3(dot(c, vec3(0.8633, -0.3262, -0.0328)), dot(c, vec3(-0.0969, 0.6338, -0.0330)), dot(c, vec3(-0.0970, -0.3262, 0.9272))) * gain + offset;
    vec3 d = vec3(dot(c, vec3(1.2360, -0.2146, -0.0216)), dot(c, vec3(-0.0638, 1.0860, -0.0217)), dot(c, vec3(-0.0638, -0.2145, 1.2780))) * gain + offset;
    float y = luma(d);
    d -= max(y - y / (1.0 + max(y - 0.30, 0.0) * 1.35), 0.0);
    return clamp(mix(l - max(luma(l) - 0.976, 0.0), d, dark), 0.0, 1.0);
}

void main() {
    vec2 h = size * 0.5, p = qt_TexCoord0 * (size + 2.0 * margin) - margin - h;
    vec3 o = outline(p, h, radius);
    float d = o.x, half_ = min(h.x, h.y), H = 2.0 * half_, big = sat((H - 64.0) / 96.0);
    vec2 n = o.yz;

    // outside: a lowered, blurred copy of the shape, and a hairline that is strongest where the edge faces sideways
    float drop = mix(4.0, 8.0, big), wide = mix(4.0, 10.0, big);
    float shadow = mix(0.0155, 0.085, big) * (1.0 + 0.6 * dark) / (1.0 + exp(1.7 * (d - n.y * drop) / wide));
    shadow *= smoothstep(margin, margin * 0.5, d); // ends before the item does
    float side = abs(n.x * n.x * n.x), ground = luma(page(p));
    float hair = (0.66 - 0.53 * sat(ground - 0.31)) * mix(0.28, 1.0, side) * sat((0.5333 - d) / pixel + 0.5);
    vec4 result = vec4(0.0, 0.0, 0.0, (1.0 - (1.0 - shadow) * (1.0 - hair)) * sat(d / pixel + 0.5) * presence);

    float cover = sat(0.5 - d / pixel);
    if (cover > 0.0) {
        float s = max(-d, 0.0);
        vec3 c = page(p - n * min(half_, 60.0) * presence * circ(s / min(H * 0.25, 20.0)));
        vec3 wide_ = diffuse(p), both = mix(max(c, wide_), min(c, wide_), dark);
        c = mix(mix(c, both, 0.9), wide_, fill);
        // the last point of the rim looks outwards
        c = mix(c, page(p + n * max(16.0, H * 0.25) * circ(s / max(16.0, 0.2 * H))), 0.6 * sat(1.0 - s) * presence);
        c = face(c, mix(mix(0.52, 0.70, large), 0.125, dark), mix(mix(1.0, 0.54, large), mix(1.0, 0.75, large), dark));
        if (big > 0.0) { // light bleeds in from around large glass
            float reach = min(0.35 * H, 40.0);
            vec3 e = page(p + n * reach * 0.8);
            float y = luma(e);
            vec3 light = mix(clamp(e * 0.35 + 0.66, 0.0, 1.0), clamp(e * 0.9 + 0.125, 0.0, 1.0), dark);
            c = mix(c, light, big * circ(s / reach) * mix(0.5 * (0.35 + 0.65 * y * y), 0.55 * y * y, dark));
        }
        float ring = (s - 8.0 * max(-n.y, 0.0)) / 5.0;
        c *= 1.0 - 0.022 * exp(-ring * ring) * (1.0 - big) * (1.0 - dark);
        float spread = 0.1736 * sat(2.0 - half_ / 48.0), up = abs(n.y), y = luma(c);
        float key = keyFill(s, 1.0, spread, 0.0, 0.75, up) + 0.15 * keyFill(s, 8.0, cos(0.65 * acos(spread)), 11.333, 1.0, up);
        c = clamp(c + key * mix(mix(0.24, 0.05, smoothstep(0.62, 0.95, y)), 0.19, dark) * presence, 0.0, 1.0);
        c = mix(c, mix(vec3(0.0), vec3(1.0), dark), 0.10 * glow);
        result = mix(result, vec4(c, 1.0), cover);
    }
    fragColor = result * qt_Opacity;
}
