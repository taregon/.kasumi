- foreground base_texto
- background base_fondo_terminal

- selection_foreground es light-ramp (oklab) 40%
- selection_background repite foreground

- color0 base_negro
- color8 es foreground light-ramp (oklab) 51.4%

- color1 base_rojo
- color9 es color1 hue-harmonize -10°

- color2 es vdc 90° de color3
- color10 es vdc 112.5 de color9, luego light-ramp (oklab) 85.8%

- color3 base_amarillo
- color11 es color3 hue-harmonize 15°

- color4 es color12 hue-harmonize 10°
- color12 es vdc 270° de color14

- color5 es color13 hue-harmonize -10°
- color13 es vdc 315° de color1

- color6 es color14 hue-harmonize -10°
- color14 es vdc 270° de color1

- color7 base_blanco
- color15 es color7 light-ramp (Oklab) 71.0%
