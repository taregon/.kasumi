# Post-install

Ocho pasos que se ejecutan a mano, en orden, sobre un Arch recién instalado. Los
números fijan ese orden; el nombre dice qué hace cada uno.

## Convención

`<NN>-<verbo>-<objeto>.sh`, kebab-case, verbos en inglés.

## Secuencia

Cada paso tiene su número, así que insertar uno nuevo entre dos no obliga a
renumerar el resto.

El orden importa: `paru` antes de `install-packages`, y `install-packages` antes
de todo lo que consuma esos paquetes.

## Grupos de paquetes

`NN-<grupo>.txt` = un grupo instalable (lo consume `30-install-packages.sh`; el
prefijo `NN-` fija el orden). `_*.txt` = cuarentena: se valida pero **no** se
instala, y el script los descubre con `group_hold_names()`, sin nombres fijos.
Estas convenciones aplican solo a los archivos de `pkgs/`.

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

- Preferir repos oficiales sobre AUR; AUR sólo cuando no hay equivalente.
- Antes de añadir o mover algo: `./30-install-packages.sh --check` (nombres) y
  `--deps <grupo>` (coste marginal por paquete). Con
  `--dry-run --install <grupo>` se ve qué falta sin instalar. El resto de modos:
  `--list`, `--all`, `--services`, `--help`.
- Un comando que usen los dotfiles debe tener su paquete declarado, no heredado
  como dependencia de otro.
- Tamaño de grupo: 4 a 13 paquetes. Excepción: `74-cli-text` (3), que se
  mantiene aparte para no mezclar herramientas de texto plano y ASCII con las de
  imagen y vídeo de `76-cli-media`.
- Si una dependencia no puede instalarse desde el propio flujo (p. ej. `paru`),
  va a un guard del script, no a un grupo.
- El script nunca reescribe estos archivos.
