# Helpers zsh autoload

## Convenciones

- Públicos: `kz<category>-<verb>`; internos: `_kz<category>-<rol>` (archivos).
  La categoría va primero para agrupar el dominio en el completado.
- `funcs/` (raíz) es `fpath`: solo comandos públicos y archivos de completado
  (`#compdef`). Conservar el `.` en `autoload -Uz funcs/*(.N:t)`: sin él zsh
  registra un fantasma por subdirectorio.
- Internos en `funcs/lib/`: zsh no recursa en `fpath` y el glob no baja al
  subdirectorio; cargar por ruta absoluta junto al consumidor.
- Helpers zsh: `local -r NOMBRE_HELPER_FILE="${${(%):-%x}:h}/lib/_kzfoo"`,
  comprobar `[[ -f ]]`, cargar con `autoload -Uz` y llamar por `${...:t}`.
- Módulos Python: `local -r NOMBRE_MODULE="${${(%):-%x}:h}/lib/<modulo>.py"` y
  `importlib.util.spec_from_file_location`, una vez por invocación y en proceso;
  sin envoltorio zsh, porque un subproceso por paso multiplica el coste.
- Nombres: `*_CMD` para comandos públicos, `*_FILE` para la ruta de un helper de
  `lib/` y `*_MODULE` para la de un módulo Python.
- `whence` y `functions_source` señalan el archivo aunque falte: sin `+X` la
  llamada da rc 1 y con `+X` queda como no-op rc 0.

## Paleta

Trabajar en un helper `kzpalette-*`: leer su cabecera y `--help`, donde vive el
contrato exacto. El techo de gamut y las escalas son aproximaciones
deterministas, no máximos exactos; no sustituirlos por búsquedas exhaustivas ni
alinear `C_oklch` con `C_aplicada` para cerrar la cuantización de `pastel`.
- La línea humana de `kzpalette-oklch-scale` no lleva rótulo de eje (`Oklch`):
  con el nombre siempre presente, ese fragmento sacaba la línea de ventanas
  chicas. No restituirlo al unificar el formato de vista con las rampas.
- En `kzpalette-hue-vdc` el campo del ángulo se alinea a la derecha en el
  ancho del token más largo (`348.75°`): ese arranca a dos espacios de la
  muestra y los más cortos se corren a la derecha dentro del campo. Es la
  alineación numérica aceptada; no perseguir dos espacios al primer dígito
  en todas las filas sin romper el borde derecho común.
- La cadena `_kzcolor-names` -> `_kzcolor-pizza` es óptima tal cual: un solo
  `curl` por lote y un solo sitio que toca la red, compartido con la ficha
  de `kzcolor-inspect` en invocaciones separadas. No fusionarla en un solo
  helper ni inlinear el fetch en cada llamante alegando llamadas de más.

## Rendimiento

`pastel` cobra por proceso, no por color. Pintar filas con SGR
(`lib/_kzcolor-sgr`, sin escape en pipe) y convertir en una sola
llamada por eje: agrupar por color, no por valor ni ángulo.
