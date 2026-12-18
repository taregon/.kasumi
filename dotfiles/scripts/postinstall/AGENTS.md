# Post-install

Ocho pasos que se ejecutan a mano, en orden, sobre un Arch recién instalado. El
nombre dice qué hace cada uno.

## Convención

`<NN>-<verbo>-<objeto>.sh`, kebab-case.

- Acción fija → verbo.
- Recurso que solo se declara → sustantivo: `pkgs/<NN>-<grupo>.txt`.

## Secuencia

El orden importa: `paru` va antes que los paquetes, y estos antes que todo lo
que los consuma.

## Grupos de paquetes

`NN-<grupo>.txt` = un grupo instalable; `30-install-packages.sh` los consume en
orden de prefijo. `_*.txt` = cuarentena: se valida pero **no** se instala, y el
script los descubre con `group_hold_names()`, sin nombres fijos. Estas
convenciones aplican solo a los archivos de `pkgs/`.

### Formato de archivo

- Primera línea de cada archivo: `# vim: filetype=conf`.
- Cada línea útil es `paquete # comentario`; el parser sólo lee el primer campo;
  la sangría se ignora.
- En cuarentena, cada línea cierra con `antes en <grupo>`; la lista va en orden
  alfabético.

### Tags (al inicio del comentario)

- `[AUR]` — el paquete no existe en repos oficiales; sólo en grupos.
- `[REV]` — sólo en cuarentena: coste de dependencias alto, no compila hoy, o
  exige una descarga desproporcionada.
- `[DESC]` — sólo en cuarentena: sin consumidor real o redundante.

### Reglas

- Antes de añadir o mover algo: `./30-install-packages.sh --check` (nombres) y
  `--deps <grupo>` (coste marginal por paquete). Con
  `--dry-run --install <grupo>` se ve qué falta sin instalar. El resto de modos:
  `--list`, `--all`, `--services`, `--help`.
- Un comando que usen los dotfiles debe tener su paquete declarado
  explícitamente.
- Tamaño de grupo: 4 a 13 paquetes. Excepción: `74-cli-text` (3), que se
  mantiene aparte para no mezclar herramientas de texto plano y ASCII con las de
  imagen y vídeo de `76-cli-media`.
- Una dependencia fuera del flujo (p. ej. `paru`) va a un guard del script.
- El script nunca reescribe estos archivos.
