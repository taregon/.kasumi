# Guía de la paleta Kasumi

Receta de origen de los colores definidos en `04-colors.conf`: cada
entrada indica la base y la operación que produce el color, con el hex
vigente en `04-colors.conf` como referencia de comparación.

## Texto y selección

- `foreground`: base de texto, `#CADBE0`
- `background`: base de fondo del terminal, `#22272B`
- `selection_foreground`: `foreground` con la propiedad `oklab-l`
  fijada a `40%` mediante `kzpalette-ramp-light`, `#3D4C50`
- `selection_background`: repite `foreground`, `#CADBE0`

## Pares de color ANSI

### Negro

- `color0`: base, `#282D32`
- `color8`: `foreground` con la propiedad `oklab-l` fijada a `51.4%`
  mediante `kzpalette-ramp-light`, `#57666A`

### Rojo

- `color1`: base, `#FF766F`
- `color9`: rotación de `color1` a `-10°` con
  `kzpalette-hue-harmonize`, `#FF6F80`

### Verde

- `color2`: fila de tono de `kzcolor-inspect` sobre `color3`
  (`#EAB260`) a `90°`, `#69D6AB`
- `color10`: fila de tono de `kzcolor-inspect` sobre `color9` a
  `112.5°`, seguida de la propiedad `oklab-l` fijada a `85.8%`
  mediante `kzpalette-ramp-light`, `#A0E19A`

### Amarillo

- `color3`: base, `#EAB260`
- `color11`: rotación de `color3` a `15°` con
  `kzpalette-hue-harmonize`, `#ffae74`

### Azul

- `color12`: fila de tono de `kzcolor-inspect` sobre `color14` a
  `270°`; `color14` proviene a su vez de la fila de tono de `color1`
  a `270°`, `#00BACC`
- `color4`: rotación de `color12` a `10°` con
  `kzpalette-hue-harmonize`, `#0099CC`

### Magenta

- `color13`: fila de tono de `kzcolor-inspect` sobre `color1` a
  `315°`, `#EA78C7`
- `color5`: rotación de `color13` a `-10°` con
  `kzpalette-hue-harmonize`, `#EA78DB`

### Cian

- `color14`: fila de tono de `kzcolor-inspect` sobre `color1` a
  `270°`, `#AE90FA`
- `color6`: rotación de `color14` a `-10°` con
  `kzpalette-hue-harmonize`, `#9490FA`

### Blanco

- `color7`: base, `#B0BDC6`
- `color15`: `color7` con la propiedad `oklab-l` fijada a `71.0%`
  mediante `kzpalette-ramp-light`, `#96a2ab`

## Operaciones actuales

### Claridad: `kzpalette-ramp-light`

- Fijar la componente L de OkLab mediante la propiedad `oklab-l`, en
  escala `0–100`
- Obtener un valor suelto como primer paso de una rampa:
  `kzpalette-ramp-light <color> <valor> "" 2 oklab-l data`
- Tomar ese primer renglón y descartar el resto de la rampa

### Matiz en HSL: `kzpalette-hue-harmonize`

- Girar el matiz en HSL, conservando la saturación y la luminosidad
  de HSL; la claridad y el croma perceptuales no se conservan
- Obtener una rotación suelta:
  `kzpalette-hue-harmonize <color> data --hue-rotations=<ángulo>`

### Matiz en OkLCh: `kzcolor-inspect`

- Girar H en OkLCh, conservando L y C del color pedido, con L acotada
  a `0.35–0.80` y C reducida hasta caber en sRGB
- Obtener una fila suelta y tomar su hex:
  `kzcolor-inspect <color> --hue-rotations=<ángulo>`

### Racimo: `kzpalette-cluster`

- Muestrear colores indistinguibles del ancla en OkLCh, bajo un
  umbral dEOKr2 dado
- Contrastar la cercanía de un valor vigente contra el resultado de
  la receta, en vez de exigir igualdad de hex

## Verificación

- Aplicar la operación indicada sobre el hex base indicado y comparar
  el resultado contra el hex de `04-colors.conf`
- Tratar como elección de racimo la diferencia entre el resultado
  directo y el hex vigente cuando el candidato cae bajo el umbral
  dEOKr2 de `kzpalette-cluster`
- Advertir que algunas entradas se desvían de la aplicación directa
  por provenir de una elección dentro de ese racimo; verificarlas por
  cercanía dEOKr2, no por igualdad
- Advertir que `color10` y `color11` no reproducen el hex vigente al
  aplicar la receta sobre las bases actuales listadas arriba;
  conservar la receta como origen documentado hasta volver a
  derivarlas
- Dejar prevalecer el hex de `04-colors.conf` cuando difiera del
  resultado directo
