#version 440
// Depth parallax: near parts of the picture (white in the depth map) move more than far ones.
// Alive wallpaper also sways / ripples what the movement mask names (scripts/alive_motion.py).
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 shift;      // in texture units
    float margin;    // cropped off each side so the shift never shows an edge
    float amp;       // sway and ripple, 0 = off
    float time;      // seconds, wraps at 1001
    vec4 onA;        // hair, clothing, leaves, grass
    vec4 onB;        // water, clouds, smoke
    vec4 blink;      // 0 open .. 1 shut, per person
    vec2 res;        // item size in pixels
    // two eyes per person: centre x, y, half length, half height (item pixels), and their tilt in radians
    vec4 e0; vec4 e1; vec4 e2; vec4 e3; vec4 e4; vec4 e5; vec4 e6; vec4 e7;
    vec4 t0;         // tilt of e0..e3
    vec4 t1;         // tilt of e4..e7
    float life;      // glow and twinkle, 0 = off
    float rain;      // 0 or 1
    float shoot;     // shooting stars, 0 or 1
    float beat;      // music level 0..1
    float breath;    // experimental breathing, 0 or 1
    float fire;      // 0 or 1
    vec4 sky;        // snow, petals, fireflies, fog: 0 or 1
    float behind;    // weather goes behind the subject: 0 off, 1 guess from depth, 2 use subjectMap
    float sparkle;   // dust and twinkle, 0 or 1
};
layout(binding = 1) uniform sampler2D source;
layout(binding = 2) uniform sampler2D depthMap;
layout(binding = 3) uniform sampler2D motionMap;
layout(binding = 4) uniform sampler2D lidMap;
layout(binding = 5) uniform sampler2D subjectMap;    // white = a person

// The upper lid travels from the top of the open eye to the lash line, along the eye's own "down", and carries
// its lashes with it. Sampled where the picture is, so it follows the parallax and the sway.
vec4 shut(vec4 c, vec2 uv, vec4 e, float a, float k) {
    if (k <= 0.0 || e.z <= 0.0) return c;
    vec2 along = vec2(cos(a), sin(a)), down = vec2(-along.y, along.x);
    vec2 q = uv * res - e.xy;
    float u = dot(q, along) / e.z, v = dot(q, down) / e.w;
    if (abs(u) > 1.9 || abs(v) > 2.4) return c;
    float arc = 1.0 - min(u * u, 1.0);
    float closed = 0.1 + 0.4 * arc;                            // the line scripts/alive_blink.py draws
    float edge = mix(-1.2 * (0.35 + 0.65 * arc), closed, k);
    vec4 l = texture(lidMap, uv + down * (closed - edge) * e.w / res);
    l *= min(1.0, texture(lidMap, uv).a / max(l.a, 0.001));    // hair and frames over the eye stay put
    float show = max(1.0 - smoothstep(edge + 0.35, edge + 0.6, v), smoothstep(0.8, 1.0, k));
    l *= show * smoothstep(0.0, 0.15, k);                      // premultiplied by Qt
    return l + c * (1.0 - l.a);
}

// k whole turns in 1001 s, so the wrap never jumps
float wave(float k, float phase) { return sin(6.2831853 * k * time / 1001.0 + phase); }

vec2 sway(vec2 uv) {
    vec4 m = texture(motionMap, uv);
    int t = int(m.r * 255.0 / 32.0 + 0.5);
    if (t == 0) return uv;                   // most of the picture: nothing to work out
    float p = m.b * 6.2831853;
    vec2 d = vec2(0.0);
    // m.g grows from root to tip, so "- m.g * n" makes the wave run down the strand instead of rocking it whole
    float g = m.g;
    float lock = 1.3 * sin(uv.x * 23.0 + uv.y * 17.0);     // neighbouring locks drift apart, not one sheet
    if (t == 1) d = onA.x * (vec2(0.008 * wave(250.0, p - g * 4.0 + lock), 0.0032 * wave(250.0, p - g * 4.0 + lock + 1.9))
                             + 0.0014 * g * wave(610.0, p - g * 9.0 + uv.x * 25.0));
    else if (t == 2) d = onA.y * vec2(0.0045 * wave(300.0, p - g * 3.5), 0.0038 * wave(360.0, p - g * 3.0 + uv.x * 14.0));
    // a tree bends as one piece: no change across it, only the height ramp in m.g
    else if (t == 3) d.x = onA.z * (0.004 * wave(180.0, p) + 0.001 * wave(410.0, p + 1.7));
    else if (t == 4) d.x = 0.007 * onA.w * wave(300.0, p + uv.x * 8.0);
    else if (t == 5) d = onB.x * (vec2(0.0032 * wave(500.0, uv.y * 90.0), 0.0025 * wave(350.0, uv.x * 60.0))
                                  + 0.0008 * wave(730.0, uv.y * 140.0 + uv.x * 40.0));
    else if (t == 6) d.x = 0.004 * onB.y * wave(40.0, p + uv.y * 5.0);
    else if (t == 7) d = onB.z * vec2(0.006 * wave(200.0, p + uv.y * 25.0), 0.003 * wave(150.0, p + uv.y * 20.0));
    // wind comes and goes: two slow swells, crossing the picture from the left
    if (t <= 4) d *= 0.75 + 0.45 * wave(70.0, -uv.x * 4.0) + 0.3 * wave(113.0, p - uv.x * 7.0);
    // hair, clothing, leaves, grass: only the free ends move, the rest stays put
    d *= (t <= 4 ? 1.4 * smoothstep(0.5, 0.95, g) : g) * amp;
    // never pull in pixels from outside the thing that moves (a face next to hair stays where it is).
    // Near such an edge the movement fades out; an on/off test left jagged, flickering outlines.
    float full = 1.0 - smoothstep(0.03, 0.1, abs(texture(motionMap, uv + d).r - m.r));
    float part = 1.0 - smoothstep(0.03, 0.1, abs(texture(motionMap, uv + d * 0.5).r - m.r));
    return uv + d * mix(0.5 * part, 1.0, full);
}
float lum(vec2 uv) { return dot(texture(source, uv).rgb, vec3(0.3, 0.6, 0.1)); }

// brightness only, so nothing can bend: coloured lights breathe slowly, small bright dots on dark twinkle
vec3 glow(vec3 c, vec2 uv) {
    float hi = max(c.r, max(c.g, c.b)), sat = hi - min(c.r, min(c.g, c.b));
    c *= 1.0 + 0.10 * life * smoothstep(0.65, 0.9, hi) * smoothstep(0.35, 0.6, sat) * wave(160.0, uv.x * 3.0 + uv.y * 2.0);
    vec2 r = 5.0 / res;
    float around = max(max(lum(uv + vec2(r.x, 0.0)), lum(uv - vec2(r.x, 0.0))), max(lum(uv + vec2(0.0, r.y)), lum(uv - vec2(0.0, r.y))));
    float star = smoothstep(0.18, 0.35, dot(c, vec3(0.3, 0.6, 0.1)) - around);
    vec2 cell = floor(uv * res / 12.0);
    float seed = fract(sin(dot(cell, vec2(12.9898, 78.233))) * 43758.5453);
    c *= 1.0 + 0.6 * life * star * wave(250.0 + floor(seed * 250.0), seed * 6.2831853);
    return min(c, vec3(1.0));
}

// soft specks of dust drifting up. k is a multiple of 64 and rows repeat every 64, so the time wrap never jumps
float specks(vec2 px, float size, float k) {
    vec2 q = px / size + vec2(0.25 * wave(60.0, px.y / size), k * time / 1001.0);
    vec2 cell = floor(q);
    cell.y = mod(cell.y, 64.0);
    float a = fract(sin(dot(cell, vec2(127.1, 311.7))) * 43758.5453);
    float b = fract(a * 57.31), c = fract(a * 113.97);
    if (a > 0.35) return 0.0;                                     // most cells stay empty
    float d = length((fract(q) - vec2(0.2 + 0.6 * b, 0.2 + 0.6 * c)) * size);
    return (1.0 - smoothstep(0.5, 1.5 + 1.5 * c, d)) * (0.6 + 0.4 * wave(120.0 + floor(b * 120.0), c * 6.2831853));
}

// thin slanted streaks falling; k is a multiple of 64 like specks(), so the wrap never jumps
float drops(vec2 px) {
    vec2 q = vec2((px.x + 0.18 * px.y) / 18.0, px.y / 140.0 - 6400.0 * time / 1001.0);
    float col = floor(q.x);
    q.y += fract(sin(col * 91.7) * 43758.5453);
    float a = fract(sin(dot(vec2(col, mod(floor(q.y), 64.0)), vec2(127.1, 311.7))) * 43758.5453);
    if (a > 0.45) return 0.0;
    return (1.0 - smoothstep(0.03, 0.09, abs(fract(q.x) - 0.5))) * smoothstep(0.35, 0.95, fract(q.y));
}

// one short streak every 11 s, somewhere in the upper part
float meteor(vec2 px) {
    float n = floor(time / 11.0), t = time - n * 11.0;
    if (t > 0.9) return 0.0;
    vec2 dir = normalize(vec2(1.0, 0.45));
    vec2 head = vec2(fract(sin(n * 12.99) * 43758.5453) * 0.7, fract(sin(n * 78.23) * 43758.5453) * 0.3) * res + dir * t * res.x * 0.4;
    float back = clamp(dot(head - px, dir), 0.0, 140.0);
    float d = length(px - (head - dir * back));
    return (1.0 - smoothstep(0.5, 2.0, d)) * (1.0 - back / 140.0) * sin(3.14159 * t / 0.9);
}

// snow and petals: one fleck per cell, falling and swaying. k is a multiple of 64 (seamless wrap, like specks)
float flakes(vec2 px, float size, float k, vec2 shape, float drift) {
    vec2 q = px / size - vec2(drift * wave(90.0, px.y / size * 0.7), k * time / 1001.0);
    vec2 cell = floor(q);
    cell.y = mod(cell.y, 64.0);
    float a = fract(sin(dot(cell, vec2(269.5, 183.3))) * 43758.5453);
    if (a > 0.3) return 0.0;
    vec2 d = (fract(q) - 0.5) * size;
    float t = 6.2831853 * a * 3.0 + wave(150.0, a * 40.0) * 2.0;       // each one turns slowly
    d = mat2(cos(t), sin(t), -sin(t), cos(t)) * d;
    return 1.0 - smoothstep(0.6, 1.2, length(d / shape));
}

float fireflies(vec2 px) {
    vec2 q = px / 160.0;
    vec2 cell = floor(q);
    float a = fract(sin(dot(cell, vec2(12.9, 78.2))) * 43758.5453);
    if (a > 0.3) return 0.0;
    vec2 at = 0.5 + 0.3 * vec2(wave(60.0 + floor(a * 200.0), a * 30.0), wave(90.0 + floor(a * 150.0), a * 50.0));
    float d = length((fract(q) - at) * 160.0);
    return exp(-d * d / 14.0) * max(0.0, wave(200.0 + floor(a * 300.0), a * 90.0));   // glow on, fade out
}

void main() {
    vec2 base = qt_TexCoord0 * (1.0 - 2.0 * margin) + margin;
    vec2 uv = base;
    if (shift != vec2(0.0)) for (int i = 0; i < 3; ++i)      // look up the depth where the pixel comes from: less tearing at outlines
        uv = base + shift * (texture(depthMap, uv).r - 0.5);
    if (amp > 0.0) uv = sway(uv);
    // near things rise a little and settle, one breath in about 4.5 s; the bottom edge stays put
    if (breath > 0.0)
        uv.y += 0.004 * life * wave(224.0, 0.0) * smoothstep(0.45, 0.7, texture(depthMap, uv).r) * (1.0 - smoothstep(0.7, 1.0, uv.y));
    float hot = 0.0;       // bright red and orange only, so skin stays still
    if (fire > 0.0 && life > 0.0) {
        vec3 s = texture(source, uv).rgb;
        hot = smoothstep(0.6, 0.85, s.r) * smoothstep(0.35, 0.55, s.r - s.b);
        uv.x += 0.0025 * life * hot * wave(700.0, uv.y * 70.0 + uv.x * 20.0);    // heat shimmer
    }
    vec4 c = texture(source, uv);
    c.rgb = min(c.rgb * (1.0 + life * hot * (0.09 * wave(900.0, uv.x * 31.0 + uv.y * 17.0) + 0.07 * wave(1700.0, uv.y * 43.0))), vec3(1.0));
    c = shut(c, uv, e0, t0.x, blink.x);
    c = shut(c, uv, e1, t0.y, blink.x);
    c = shut(c, uv, e2, t0.z, blink.y);
    c = shut(c, uv, e3, t0.w, blink.y);
    c = shut(c, uv, e4, t1.x, blink.z);
    c = shut(c, uv, e5, t1.y, blink.z);
    c = shut(c, uv, e6, t1.z, blink.w);
    c = shut(c, uv, e7, t1.w, blink.w);
    if (life > 0.0 && sparkle > 0.0) c.rgb = glow(c.rgb, uv);
    if (life > 0.0 && beat > 0.0)      // coloured lights jump with the music
        c.rgb = min(c.rgb * (1.0 + 0.3 * life * beat * smoothstep(0.55, 0.9, max(c.r, max(c.g, c.b)))), vec3(1.0));
    vec3 bare = c.rgb;    // the picture before anything falls or floats over it
    if (life > 0.0 && sparkle > 0.0) {      // in screen space: they float in front of the picture
        vec2 px = qt_TexCoord0 * res;
        c.rgb += vec3(0.85, 0.8, 1.0) * life * (0.45 * specks(px, 90.0, 128.0) + 0.25 * specks(px + 37.0, 55.0, 64.0)) * (1.0 - c.rgb);
    }
    if (life > 0.0 && shoot > 0.0)     // only over dark sky
        c.rgb += vec3(life * meteor(qt_TexCoord0 * res) * (1.0 - smoothstep(0.15, 0.35, dot(c.rgb, vec3(0.3, 0.6, 0.1))))) * (1.0 - c.rgb);
    if (life > 0.0 && fire > 0.0) {      // embers rise, more of them towards the bottom
        vec2 px = qt_TexCoord0 * res;
        float ember = specks(px, 60.0, 1280.0) + 0.7 * specks(px + 19.0, 38.0, 1600.0);
        c.rgb += vec3(1.0, 0.5, 0.12) * (life * ember * smoothstep(0.05, 0.9, qt_TexCoord0.y)) * (1.0 - c.rgb);
    }
    if (life > 0.0) {
        vec2 px = qt_TexCoord0 * res;
        float ground = smoothstep(0.35, 1.0, qt_TexCoord0.y);
        if (sky.w > 0.0) {             // fog: two soft bands sliding along the lower part
            float f = 0.5 + 0.25 * wave(20.0, px.x / 260.0 + px.y / 130.0) + 0.25 * wave(33.0, -px.x / 150.0 + px.y / 90.0);
            c.rgb = mix(c.rgb, vec3(0.7, 0.72, 0.8), 0.35 * life * ground * f);
        }
        if (sky.x > 0.0) c.rgb += vec3(0.95) * (life * (flakes(px, 48.0, 640.0, vec2(3.0), 0.3) + 0.6 * flakes(px + 23.0, 30.0, 640.0, vec2(1.8), 0.4))) * (1.0 - c.rgb);
        if (sky.y > 0.0) c.rgb = mix(c.rgb, vec3(1.0, 0.65, 0.75), life * flakes(px, 110.0, 384.0, vec2(7.0, 3.5), 0.3));
        if (sky.z > 0.0) c.rgb += vec3(0.85, 1.0, 0.4) * (life * fireflies(px)) * (1.0 - c.rgb);
    }
    if (life > 0.0 && rain > 0.0)
        c.rgb += vec3(0.6, 0.7, 0.9) * (0.5 * life * drops(qt_TexCoord0 * res)) * (1.0 - c.rgb);
    if (behind > 0.0) {
        float who = behind > 1.5 ? texture(subjectMap, uv).r : smoothstep(0.6, 0.75, texture(depthMap, uv).r);
        c.rgb = mix(c.rgb, bare, who);
    }
    fragColor = c * qt_Opacity;
}
