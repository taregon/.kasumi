# Guía de la paleta Kasumi

Receta de origen de los colores definidos en `04-colors.conf`: cada entrada
indica la base y la operación que produce el color. Las referencias nombran
slots de kitty, sin duplicar valores: el valor de cada slot se lee de
`04-colors.conf`, única fuente de los hex.

## Texto y selección

- `foreground`: fila de tono de `kzcolor-inspect` sobre `color6` a `348.75°`,
  seguida de `kzpalette-ramp-chroma` en `0.0170` y de la propiedad `oklab-l`
  fijada a `84.8%` mediante `kzpalette-ramp-light`
- `background`: **base** de fondo del terminal
- `selection_foreground`: paso `100` de la escala de `kzpalette-oklch-scale`
  sobre `background` con ancla `600`
- `selection_background`: repite `foreground`

## Pares de color ANSI

### Negro

- `color0`: paso `600` de la escala de `kzpalette-oklch-scale` sobre
  `background` con ancla `700`
- `color8`: paso `200` de la escala de `kzpalette-oklch-scale` sobre
  `background` con ancla `700`

### Rojo

- `color1`: **base**
- `color9`: rotación de `color1` a `-10°` con `kzpalette-hue-harmonize`

### Amarillo

- `color3`: **base**
- `color11`: rotación de `color3` a `10°` con `kzpalette-hue-harmonize`

### Verde

- `color2`: fila de tono de `kzcolor-inspect` sobre `color3` a `90°`
- `color10`: rotación de `color2` a `-30°` con `kzpalette-hue-harmonize`

### Magenta

- `color5`: rotación de `color13` a `-10°` con `kzpalette-hue-harmonize`
- `color13`: fila de tono de `kzcolor-inspect` sobre `color1` a `315°`

### Cian

- `color6`: rotación de `color14` a `-15°` con `kzpalette-hue-harmonize`
- `color14`: fila de tono de `kzcolor-inspect` sobre `color1` a `270°`

### Azul

- `color4`: rotación de `color12` a `10°` con `kzpalette-hue-harmonize`
- `color12`: fila de tono de `kzcolor-inspect` sobre `color14` a `270°`

### Blanco

- `color7`: paso `200` de la escala de `kzpalette-oklch-scale` sobre
  `foreground` con ancla `100`
- `color15`: paso `300` de la escala de `kzpalette-oklch-scale` sobre
  `foreground` con ancla `100`

## Operaciones actuales

### Claridad: `kzpalette-ramp-light`

- Fijar la componente L de OkLab mediante la propiedad `oklab-l`, en escala
  `0–100`
- Obtener un valor suelto como primer paso de una rampa:
  `kzpalette-ramp-light <color> <valor> "" 2 oklab-l data`
- Tomar ese primer renglón y descartar el resto de la rampa

### Croma OkLCh: `kzpalette-ramp-chroma`

- Mover solo la croma OkLCh al valor indicado, con L y H constantes salvo la
  cuantización
- Obtener un valor suelto como primer paso de una rampa:
  `kzpalette-ramp-chroma <color> <valor> "" 2 data`
- Tomar ese primer renglón y descartar el resto de la rampa

### Escala OkLCh: `kzpalette-oklch-scale`

- Generar una escala de pasos `100–900` en Oklch con hue constante, declarando
  en qué paso vive el color dado
- Obtener un paso suelto y tomar su fila:
  `kzpalette-oklch-scale <color> <ancla> dark normal data`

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
- Documentar como variación de racimo las entradas cuyo valor vigente aparece en
  el racimo del resultado directo: `color0`, `color12` y `color14`
- Advertir que `color10` no reproduce el valor vigente al aplicar la receta
  sobre las bases actuales ni aparece en el racimo del resultado directo;
  conservar la receta como origen documentado hasta volver a derivarlo
- Dejar prevalecer el valor de `04-colors.conf` cuando difiera del resultado
  directo

### Método inverso para recuperar un parámetro

- Ante una diferencia entre el resultado directo y el valor vigente, medir en el
  valor vigente la propiedad que la operación fija o gira
- `kzpalette-ramp-light`: componente L de OkLab del valor vigente, multiplicada
  por 100
- `kzpalette-hue-harmonize`: diferencia de matiz HSL entre el valor vigente y la
  base, normalizada a `(-180°, 180°]`
- Fila de tono de `kzcolor-inspect`: diferencia de matiz OkLCh entre el valor
  vigente y la base, módulo 360
- Redondear la medida a un decimal y aplicarla hacia adelante como parámetro
  candidato
- Aceptar el parámetro solo si la aplicación directa reproduce el valor vigente
  al bit; comprobar un valor vecino para acotar la sensibilidad a la
  cuantización
- Si ningún parámetro reproduce el valor vigente, buscar ese valor en el racimo
  del resultado directo con `kzpalette-cluster`
- Clasificar cada entrada como exacta, variación de racimo o sin confirmar, y
  reflejar la clase en las advertencias de esta sección
- Ejemplo en `color8`: la L medida del valor vigente es 49.91%; el candidato
  `49.9%` reproduce exacto hacia adelante, y el vecino `50.0%` ya difiere por 1
  LSB
