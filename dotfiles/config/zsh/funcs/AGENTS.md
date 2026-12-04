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
  `autoload -Uz "$NOMBRE_HELPER_FILE"`; la llamada usa `"${...:t}"` (el
  basename es el nombre de la función). Ventaja: independiente de `fpath`.
  `autoload` y `autoload +X` marcan `functions_source` con la ruta aunque el
  archivo falte: `whence` y `functions_source` no distinguen la ausencia. Sin
  `+X`, la llamada falla con rc 1; con `+X`, queda como no-op rc 0.
- Módulos Python: `local -r MODULO="${${(%):-%x}:h}/lib/<modulo>.py"` y carga
  directa con `importlib.util.spec_from_file_location`, una vez por invocación y
  en proceso. Sin envoltorio zsh intermedio: un subproceso por paso cuesta ~5x
  más (9 pasos: 335 ms vs 65 ms).
- Nombres: `*_CMD` para un comando público invocado por nombre, `*_FILE` para la
  ruta de un helper de `lib/`, `*_MODULE` para la de un módulo Python.
