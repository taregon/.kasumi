# Helpers zsh autoload

Reglas específicas de los helpers en `dotfiles/config/zsh/funcs/`.

- Públicos: `kz<category>-<verb>`; internos: `_kz<category>-<verb>` (archivos).
- `funcs/` (raíz) es `fpath`: solo texto zsh. Un `.py` ahí lo registra
  `autoload -Uz funcs/*(.N:t)` como si fuera una función y al invocarlo da
  `parse error near ')'`.
- Módulos Python compartidos: `funcs/lib/`. zsh no recursa en `fpath`, así que
  no se autoloadan; el calificador `.` del glob de `.zshrc` tampoco entra en el
  subdirectorio. El consumidor los carga directo, una vez por invocación y en
  proceso: `helper_py="${${(%):-%x}:h}/lib/<modulo>.py"` +
  `importlib.util.spec_from_file_location`. No quitar el `.` de ese glob: sin
  él zsh marca una función fantasma por cada subdirectorio.
- Sin envoltorio zsh intermedio sobre un módulo: quien necesita `fit_chroma()`
  lo importa. Un subproceso por paso cuesta ~5x más (9 pasos: 335 ms vs 65 ms)
  y solo reinicia el intérprete.
