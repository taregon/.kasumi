# Helpers zsh autoload

Reglas específicas de los helpers en `dotfiles/config/zsh/funcs/`.

- Públicos: `kz<category>-<verb>`; internos: `_kz<category>-<verb>` (archivos).
- `funcs/` (raíz) es `fpath`: solo comandos públicos y archivos de completado
  (`#compdef`, p. ej. `_kzsearch-bat`). Un `.py` o un helper interno ahí lo
  registra `autoload -Uz funcs/*(.N:t)` como si fuera una función.
- Internos en `funcs/lib/`: helpers zsh `_kz*` y módulos Python. zsh no recursa
  en `fpath` y el calificador `.` del glob tampoco entra al subdirectorio, así
  que nada de `lib/` se autoloada: el consumidor lo carga por **ruta absoluta**,
  junto a su propio archivo. No quitar el `.` de ese glob: sin él zsh marca una
  función fantasma por cada subdirectorio.
- Helpers zsh: `local -r NOMBRE_HELPER_FILE="${${(%):-%x}:h}/lib/_kzfoo-verb"`,
  comprobar `[[ -f "$NOMBRE_HELPER_FILE" ]]` y cargar con
  `autoload -Uz "$NOMBRE_HELPER_FILE"`; la llamada usa `"${...:t}"` (el basename
  es el nombre de la función). Ventaja: independiente de `fpath`. `autoload` y
  `autoload +X` marcan `functions_source` con la ruta aunque el archivo falte:
  `whence` y `functions_source` no distinguen la ausencia. Sin `+X`, la llamada
  falla con rc 1; con `+X`, queda como no-op rc 0.
- Módulos Python: `local -r MODULO="${${(%):-%x}:h}/lib/<modulo>.py"` y carga
  directa con `importlib.util.spec_from_file_location`, una vez por invocación y
  en proceso. Sin envoltorio zsh intermedio: un subproceso por paso cuesta ~5x
  más (9 pasos: 335 ms vs 65 ms).
- Nombres: `*_CMD` para un comando público invocado por nombre, `*_FILE` para la
  ruta de un helper de `lib/`, `*_MODULE` para la de un módulo Python.

## Contrato de las rampas de color

`kzpalette-ramp-chroma` no persigue un techo exacto: `gamut_ceiling()` en
`lib/_kzpalette_oklch_fit.py` lo estima con búsqueda gruesa y bisección para la
L y H del base. El resultado es determinista y aproximado; no sustituirlo por
una búsqueda exhaustiva.

Sin `max`, o con un `max` por encima del techo, el último paso cae en él. Con un
`max` menor la rampa termina en `max`; si `min` alcanza o supera el techo, falla
con rc 2. `C_aplicada` se trunca a 4 decimales y puede quedar hasta 0.0001 por
debajo del techo estimado.

`C_oklch` queda por debajo de `C_aplicada` cuando `pastel` cuantiza a 8 bits: en
`#FFC674`, 0.1290 aplicado frente a 0.1269 medido. No alinear las columnas ni
añadir precisión para cerrar esa diferencia: separar lo pedido de lo medido es
el contrato de `data`.

En `block`, `kzpalette-ramp-chroma` muestra la misma C cruda que en `data`;
`kzpalette-ramp-hsl` y `kzpalette-ramp-light` muestran porcentajes que replican
la escala de `min`/`max`. No cambiar esas escalas ni la precisión sin decisión
explícita.

## Rendimiento al imprimir y al convertir

`pastel` cuesta **por proceso, no por color**: arrancarlo son ~1.5 ms y con 455
colores la misma llamada sube solo a ~3 ms. Ninguna de las dos formas es
incorrecta; al imprimir muchas filas una se vuelve mucho más rápida.

- **Pintar filas con `printf` y SGR, no con un `pastel paint` por fila.** Es lo
  único que cambia al escalar: 1.4 ms por fila con `pastel paint` frente a 0.006
  ms con `printf`. En 20 filas son ~28 ms, y en `kzpalette-spaces-blend` (5
  celdas por fila) 82 → 12 ms. Patrón en `kzpalette-hue-harmonize`, que ya no
  lanza ningún `paint` y va a 1.7 ms/fila: `local -r SGR=$'\033['`, RGB del hex
  con `$((16#${color:1:2}))`, `printf '%s38;2;%sm…%s' "$SGR" "$rgb" "$C_RST"`, y
  todo detrás de `[[ -t 1 ]]` para que en tubería no salga ningún escape.
  Recordar que el fondo es `48;2;` y que `pastel textcolor` solo devuelve negro
  o blanco. El caso general ya está en `lib/_kzpalette-paintrow`:
  `_kzpalette-paintrow [-n] <hex> <texto>` hace exactamente eso y es lo que usan
  las rampas, `kzpalette-oklch-scale` y `kzpalette-spaces-blend`; se carga como
  los demás helpers de `lib/` (`*_FILE`, `[[ -f ]]`, `autoload -Uz`) y degrada a
  texto plano con un hex que no sea `#rrggbb` o sin TTY. Solo cubre «un hex, un
  texto, color de frente»: con varios tramos por línea no conviene.
  `kzpalette-hue-harmonize` pinta cinco tramos con tres estilos (chip con fondo
  `48;2;` y texto de contraste, valores en color8, nombre y `[*]` en el color de
  la fila) y sigue con su `printf` único: trocearlo en llamadas al helper cuesta
  8.1 ms frente a 1.3 ms en 39 filas, sin quitar ningún proceso.
- **Convertir por lotes en el eje del color.** `format`, `rotate` y `set`
  aceptan varios colores por llamada, y el coste no crece con la cantidad; `set`
  y `rotate` fijan un valor por llamada, así que lo que no se puede agrupar es
  el eje del valor o del ángulo. Convertir dentro de un bucle un color por vez
  es lo que hace lento a `kzpalette-cluster` (una llamada por candidato de la
  rejilla): recoger los candidatos y convertir la lista de una vez lo deja en
  ~9x menos (649 → 72 ms) con salida idéntica.
- **`python3` no es el problema a vigilar**: ~20-34 ms una vez por invocación,
  no por fila. Si una función tarda más de lo que suman sus arranques de
  `pastel`, el bucle de procesos es el que sobra, no el intérprete.
