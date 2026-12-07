#version 460 core
#include <flutter/runtime_effect.glsl>

// Лента чата как простыня, которую встряхивают: снизу вверх бегут складки,
// картинка изгибается вместе с ними, гребни ловят свет, впадины уходят в тень.
uniform vec2 uSize;     // ставит движок: размер ленты
uniform float uTime;    // секунды
uniform float uAmp;     // сила встряхивания 0…1, от громкости
uniform sampler2D uTex; // ставит движок: картинка ленты

out vec4 fragColor;

// Высота полотна в точке: две складки разной длины бегут вверх, чуть наискосок и с изгибом.
float height(vec2 p) {
  float x = p.x / uSize.x, y = p.y / uSize.y;
  float k = 6.2831853 / (uSize.y * 0.7);
  float bend = 0.9 * sin(x * 2.7 + uTime * 1.1) + 0.5 * sin(x * 5.3 - uTime * 0.7);
  float a = p.y * k + uTime * 4.2 + bend;
  float b = p.y * k * 1.9 - p.x * k * 0.35 + uTime * 6.1;
  // Ближе к кнопке микрофона (низ) полотно ходит сильнее.
  float env = 0.35 + 0.65 * y * y;
  return env * (sin(a) + 0.38 * sin(b));
}

void main() {
  vec2 p = FlutterFragCoord().xy;
  float h = height(p);
  vec2 g = vec2(height(p + vec2(1.0, 0.0)) - h, height(p + vec2(0.0, 1.0)) - h);
  float k = 6.2831853 / (uSize.y * 0.7);
  vec2 slope = g / k; // наклон полотна, примерно −1…1

  // Сдвиг: полотно поднимается и опускается, а на склонах картинка тянется.
  vec2 off = vec2(slope.x * 14.0, h * 22.0 + slope.y * 10.0) * uAmp;
  vec2 uv = clamp((p - off) / uSize, vec2(0.0), vec2(1.0));
  vec4 c = texture(uTex, uv);

  // Свет сверху: склон к свету светлее, от света темнее.
  float light = -slope.y * 0.2 * uAmp;
  c.rgb = clamp(c.rgb + vec3(light) * c.a, 0.0, 1.0);
  fragColor = c;
}
