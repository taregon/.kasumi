# Grupos de paquetes del post-install

`NN-<grupo>.txt` = un grupo instalable (lo consume `../30-install-packages.sh`; el
prefijo `NN-` fija el orden). `_*.txt` = cuarentena: se valida pero **no**
se instala, y el script los descubre con `group_hold_names()`, sin nombres fijos.

## Formato de línea

`paquete # comentario`. El parser sólo lee el primer campo; la sangría se
ignora. Primera línea de cada archivo: `# vim: filetype=conf`.

## Tags (al inicio del comentario)

- `[AUR]` — el paquete no existe en repos oficiales; sólo en grupos.
- `[REV]` — sólo en cuarentena: coste de dependencias alto, no compila hoy,
  o exige una descarga desproporcionada.
- `[DESC]` — sólo en cuarentena: sin consumidor real o redundante.

En cuarentena, cada línea cierra con `antes en <grupo>` para poder
devolverla a su sitio; la lista va en orden alfabético.

## Reglas

- Preferir repos oficiales sobre AUR; AUR sólo cuando no hay equivalente.
- Antes de añadir o mover algo: `../30-install-packages.sh --check` (nombres) y
  `--deps <grupo>` (coste marginal por paquete).
  Con `--dry-run --install <grupo>` se ve qué falta sin instalar.
- Un comando que usen los dotfiles debe tener su paquete declarado, no
  heredado como dependencia de otro.
- Tamaño de grupo: 4 a 13 paquetes. Excepción: `74-cli-text` (3), que se
  mantiene aparte para no mezclar herramientas de texto plano y ASCII con
  las de imagen y vídeo de `76-cli-media`.
- Si una dependencia no puede instalarse desde el propio flujo
  (p. ej. `sudo`), va a un guard del script, no a un grupo.
- El script nunca reescribe estos archivos.
