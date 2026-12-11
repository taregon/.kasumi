# Guía de la paleta Kasumi

Receta de origen de los colores definidos en `04-colors.conf`: cada
entrada indica la base y la operación que produce el color. Las
referencias nombran slots de kitty, sin duplicar valores: el valor de
cada slot se lee de `04-colors.conf`, única fuente de los hex.

## Texto y selección

- `foreground`: base de texto
- `background`: base de fondo del terminal
- `selection_foreground`: `foreground` con la propiedad `oklab-l`
  fijada a `40%` mediante `kzpalette-ramp-light`
- `selection_background`: repite `foreground`

## Pares de color ANSI

### Negro

- `color0`: base
- `color8`: `foreground` con la propiedad `oklab-l` fijada a `51.4%`
  mediante `kzpalette-ramp-light`

### Rojo

- `color1`: base
- `color9`: rotación de `color1` a `-10°` con
  `kzpalette-hue-harmonize`

### Verde

- `color2`: fila de tono de `kzcolor-inspect` sobre `color3` a `90°`
- `color10`: fila de tono de `kzcolor-inspect` sobre `color9` a
  `112.5°`, seguida de la propiedad `oklab-l` fijada a `85.8%`
  mediante `kzpalette-ramp-light`

### Amarillo

- `color3`: base
- `color11`: rotación de `color3` a `15°` con
  `kzpalette-hue-harmonize`

### Azul

- `color12`: fila de tono de `kzcolor-inspect` sobre `color14` a
  `270°`; `color14` proviene a su vez de la fila de tono de `color1`
  a `270°`
- `color4`: rotación de `color12` a `10°` con
  `kzpalette-hue-harmonize`

### Magenta

- `color13`: fila de tono de `kzcolor-inspect` sobre `color1` a `315°`
- `color5`: rotación de `color13` a `-10°` con
  `kzpalette-hue-harmonize`

### Cian

- `color14`: fila de tono de `kzcolor-inspect` sobre `color1` a `270°`
- `color6`: rotación de `color14` a `-10°` con
  `kzpalette-hue-harmonize`

### Blanco

- `color7`: base
- `color15`: `color7` con la propiedad `oklab-l` fijada a `71.0%`
  mediante `kzpalette-ramp-light`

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
- Obtener una fila suelta y tomar su color:
  `kzcolor-inspect <color> --hue-rotations=<ángulo>`

### Racimo: `kzpalette-cluster`

- Muestrear colores indistinguibles del ancla en OkLCh, bajo un
  umbral dEOKr2 dado
- Contrastar la cercanía de un valor vigente contra el resultado de
  la receta, en vez de exigir igualdad de hex

## Verificación

- Aplicar la operación indicada sobre el valor del slot base y
  comparar el resultado contra el valor de `04-colors.conf`
- Tratar como elección de racimo la diferencia entre el resultado
  directo y el valor vigente cuando el candidato cae bajo el umbral
  dEOKr2 de `kzpalette-cluster`
- Advertir que algunas entradas se desvían de la aplicación directa
  por provenir de una elección dentro de ese racimo; verificarlas por
  cercanía dEOKr2, no por igualdad
- Advertir que `color10` y `color11` no reproducen el valor vigente
  al aplicar la receta sobre las bases actuales; conservar la receta
  como origen documentado hasta volver a derivarlas
- Dejar prevalecer el valor de `04-colors.conf` cuando difiera del
  resultado directo
