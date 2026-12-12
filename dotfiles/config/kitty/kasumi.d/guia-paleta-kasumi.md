# Guía de la paleta Kasumi

Receta de origen de los colores definidos en `04-colors.conf`: cada entrada
indica la base y la operación que produce el color. Las referencias nombran
slots de kitty, sin duplicar valores: el valor de cada slot se lee de
`04-colors.conf`, única fuente de los hex.

## Texto y selección

- `foreground`: base de texto
- `background`: base de fondo del terminal
- `selection_foreground`: `foreground` con la propiedad `oklab-l` fijada a `40%`
  mediante `kzpalette-ramp-light`
- `selection_background`: repite `foreground`

## Pares de color ANSI

### Negro

- `color0`: base
- `color8`: `foreground` con la propiedad `oklab-l` fijada a `51.4%` mediante
  `kzpalette-ramp-light`

### Rojo

- `color1`: base
- `color9`: rotación de `color1` a `-10°` con `kzpalette-hue-harmonize`

### Verde

- `color2`: base
- `color10`: fila de tono de `kzcolor-inspect` sobre `color9` a `112.5°`,
  seguida de la propiedad `oklab-l` fijada a `85.8%` mediante
  `kzpalette-ramp-light`

### Amarillo

- `color3`: fila de tono de `kzcolor-inspect` sobre `color2` a `270°`
- `color11`: rotación de `color3` a `10°` con `kzpalette-hue-harmonize`

### Azul

- `color4`: rotación de `color12` a `10°` con `kzpalette-hue-harmonize`
- `color12`: fila de tono de `kzcolor-inspect` sobre `color14` a `270°`

### Magenta

- `color5`: rotación de `color13` a `-10°` con `kzpalette-hue-harmonize`
- `color13`: fila de tono de `kzcolor-inspect` sobre `color1` a `315°`

### Cian

- `color6`: rotación de `color14` a `-10°` con `kzpalette-hue-harmonize`
- `color14`: fila de tono de `kzcolor-inspect` sobre `color1` a `270°`

### Blanco

- `color7`: base
- `color15`: `color7` con la propiedad `oklab-l` fijada a `71.0%` mediante
  `kzpalette-ramp-light`

## Operaciones actuales

### Claridad: `kzpalette-ramp-light`

- Fijar la componente L de OkLab mediante la propiedad `oklab-l`, en escala
  `0–100`
- Obtener un valor suelto como primer paso de una rampa:
  `kzpalette-ramp-light <color> <valor> "" 2 oklab-l data`
- Tomar ese primer renglón y descartar el resto de la rampa

### Matiz en HSL: `kzpalette-hue-harmonize`

- Girar el matiz en HSL, conservando la saturación y la luminosidad de HSL; la
  claridad y el croma perceptuales no se conservan
- Obtener una rotación suelta:
  `kzpalette-hue-harmonize <color> data --hue-rotations=<ángulo>`

### Matiz en OkLCh: `kzcolor-inspect`

- Girar H en OkLCh, conservando L y C del color pedido, con L acotada a
  `0.35–0.80` y C reducida hasta caber en sRGB
- Obtener una fila suelta y tomar su color:
  `kzcolor-inspect <color> --hue-rotations=<ángulo>`

### Racimo: `kzpalette-cluster`

- Muestrear colores indistinguibles del ancla en OkLCh, bajo un umbral dEOKr2
  dado
- Contrastar la cercanía de un valor vigente contra el resultado de la receta,
  en vez de exigir igualdad de hex

## Verificación

- Aplicar la operación indicada sobre el valor del slot base y comparar el
  resultado contra el valor de `04-colors.conf`
- Tratar como elección de racimo la diferencia entre el resultado directo y el
  valor vigente cuando el candidato cae bajo el umbral dEOKr2 de
  `kzpalette-cluster`
- Documentar como variación de racimo las entradas cuyo valor vigente aparece
  en el racimo del resultado directo: `selection_foreground`, `color12`,
  `color14` y `color15`
- Advertir que `color8`, `color6` y `color10` no reproducen el valor vigente al
  aplicar la receta sobre las bases actuales ni aparecen en el racimo del
  resultado directo; conservar la receta como origen documentado hasta volver
  a derivarlas
- Dejar prevalecer el valor de `04-colors.conf` cuando difiera del resultado
  directo
