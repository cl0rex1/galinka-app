#version 460 core
#include <flutter/runtime_effect.glsl>

// Свечение под голосовое: светлое в ленте мягко светится (bloom), из правого нижнего угла,
// от микрофона, веером расходится светлый туман. Громче голос — ярче и выше.
uniform vec2 uSize;     // ставит движок, в физических пикселях
uniform float uTime;    // секунды
uniform float uLevel;   // 0…1, сглаженная громкость вместе с появлением
uniform float uDpr;     // плотность пикселей: дальше всё в логических точках
uniform sampler2D uTex; // ставит движок

out vec4 fragColor;

vec4 tap(vec2 p) { return texture(uTex, clamp(p * uDpr / uSize, vec2(0.0), vec2(1.0))); }

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

float noise(vec2 p) {
  vec2 i = floor(p), f = fract(p);
  vec2 u = f * f * (3.0 - 2.0 * f);
  return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

float fbm(vec2 p) {
  float v = 0.0, a = 0.5;
  for (int i = 0; i < 4; i++) {
    v += a * noise(p);
    p *= 2.03;
    a *= 0.5;
  }
  return v;
}

void main() {
  vec2 p = FlutterFragCoord().xy / uDpr;
  vec2 size = uSize / uDpr;
  vec4 c = tap(p);

  // Bloom: вокруг светлого — ореол. Считаем, какая доля соседей светлая: внутри пузыря почти все,
  // и там не светим, чтобы текст не выгорал; у края снаружи — часть, там и появляется сияние.
  float cov = 0.0, jitter = hash(p) * 6.2832; // случайный поворот — вместо двойников букв мягкое зерно
  for (int ring = 1; ring <= 3; ring++) {
    float r = float(ring) * (6.0 + 8.0 * uLevel);
    for (int i = 0; i < 8; i++) {
      float a = float(i) * 0.785398 + float(ring) * 0.39 + jitter;
      vec3 s = tap(p + vec2(cos(a), sin(a)) * r).rgb;
      cov += smoothstep(0.45, 0.7, dot(s, vec3(0.299, 0.587, 0.114))) / float(ring);
    }
  }
  cov /= 8.0 * 1.8333;
  float self = smoothstep(0.45, 0.7, dot(c.rgb, vec3(0.299, 0.587, 0.114)));
  // Ближние соседи: буква внутри светлого пузыря окружена светлым — там ничего не добавляем.
  float near = 0.0;
  for (int i = 0; i < 4; i++) {
    float a = float(i) * 1.5708 + 0.785398;
    near += smoothstep(0.45, 0.7, dot(tap(p + vec2(cos(a), sin(a)) * 4.0).rgb, vec3(0.299, 0.587, 0.114)));
  }
  float inside = smoothstep(0.25, 0.6, max(self, near / 4.0));
  float halo = cov * (1.0 - smoothstep(0.5, 0.8, cov)) * (1.0 - inside);

  // Свет идёт из правого нижнего угла, от микрофона: клубы тумана расходятся от него веером,
  // с голосом дотягиваются дальше и гуще.
  vec2 corner = vec2(size.x - 30.0, size.y + 30.0);
  vec2 rel = p - corner;
  float d = length(rel) / size.y;
  float reach = 0.25 + 0.55 * uLevel;
  float fall = exp(-d / reach);
  float ang = atan(rel.y, rel.x);
  vec2 np = vec2(ang * 3.2, length(rel) / 120.0 - uTime * 0.45);
  float cloud = fbm(np) * 1.5 - 0.3;
  float fog = max(cloud, 0.0) * fall;
  float floor = exp(-d / (0.1 + 0.14 * uLevel));
  halo *= 0.3 + 0.7 * exp(-d / (0.45 + 0.5 * uLevel));
  vec3 tint = vec3(0.86, 0.9, 1.0);

  // Внутри светлых пузырей туман не ложится — текст в них остаётся чётким.
  float open = (1.0 - smoothstep(0.4, 0.75, cov)) * (1.0 - inside);
  c.rgb += tint * (halo * (0.35 + 0.9 * uLevel) + open * (fog * (0.05 + 0.28 * uLevel) + floor * (0.08 + 0.3 * uLevel)));
  fragColor = vec4(clamp(c.rgb, 0.0, 1.0), max(c.a, 1.0));
}
