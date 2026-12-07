#version 460 core
#include <flutter/runtime_effect.glsl>

// «Бас» под голосовое: на ударе лента подаётся вперёд и пружинит, от микрофона
// прокатывается ударная волна (кольцо, которое преломляет картинку), цвета на миг расслаиваются.
uniform vec2 uSize;     // ставит движок
uniform vec2 uOrigin;   // откуда идут волны — кнопка микрофона
uniform float uPunch;   // толчок: 0 — покой, > 0 — экран подан вперёд
uniform vec3 uRadius;   // радиусы трёх последних волн, px
uniform vec3 uPower;    // их сила 0…1
uniform float uDpr;     // плотность пикселей: всё выше — в логических точках
uniform sampler2D uTex; // ставит движок

out vec4 fragColor;

vec4 tap(vec2 p) { return texture(uTex, clamp(p * uDpr / uSize, vec2(0.0), vec2(1.0))); }

void main() {
  vec2 p = FlutterFragCoord().xy / uDpr;
  // Толчок: картинка растягивается от микрофона, как мембрана динамика.
  vec2 q = uOrigin + (p - uOrigin) / (1.0 + uPunch);
  vec2 d = q - uOrigin;
  float dist = max(length(d), 1.0);
  vec2 dir = d / dist;

  // Ударная волна: перед фронтом картинку поджимает, за ним растягивает.
  float push = 0.0;
  float glow = 0.0;
  for (int i = 0; i < 3; i++) {
    float x = (dist - uRadius[i]) / 38.0;
    float band = exp(-x * x);
    push += x * band * uPower[i];
    glow += band * uPower[i];
  }
  vec2 off = dir * push * 26.0;

  // Расслоение цветов на ударе — сильнее у фронта волны.
  vec2 split = dir * (uPunch * 90.0 + glow * 3.0);
  vec4 c = tap(q - off);
  c.r = tap(q - off + split).r;
  c.b = tap(q - off - split).b;
  // Фронт волны чуть светлее, как сжатый воздух.
  c.rgb = clamp(c.rgb + vec3(glow * 0.07) * c.a, 0.0, 1.0);
  fragColor = c;
}
