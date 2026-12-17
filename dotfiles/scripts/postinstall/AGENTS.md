# Post-install

Ocho pasos que se ejecutan a mano, en orden, sobre un Arch recién instalado.
Los números fijan ese orden; el nombre dice qué hace cada uno.

## Convención

`<NN>-<verbo>-<objeto>.sh`, kebab-case, verbos en inglés (el mismo
vocabulario que `../helpers/kas-*`).

| verbo | hace | no hace |
|---|---|---|
| `install` | deja algo instalado (paquete, build AUR) | escribir config del sistema |
| `configure` | escribe o modifica configuración, con respaldo previo | instalar paquetes nuevos |
| `verify` | diagnostica e informa | cambiar nada |

## Secuencia

Cada paso tiene su decena, así que insertar uno nuevo entre dos no obliga a
renumerar el resto (25 entra entre `20-` y `30-`).

```
00  configure-limine        fondo de arranque en limine.conf
10  configure-pacman        opciones de pacman.conf
20  install-paru            helper de AUR, en directorio aislado
30  install-packages        grupos de pkgs/*.txt (ver pkgs/AGENTS.md)
40  configure-btrfs         btrfsmaintenance y sus timers
50  install-virtual-cam     v4l2loopback para compartir pantalla
60  configure-ly-session    sesión Sway con GPU Intel para ly
70  verify-seatd            seatd usable antes de arrancar la sesión
```

El orden importa: `paru` antes de `install-packages` (hay 10 paquetes AUR),
y `install-packages` antes de todo lo que consuma esos paquetes.

## Referencias

Los pasos no se llaman entre sí. El único con contrato de argumentos es
`30-install-packages.sh` (`--list`, `--check`, `--deps`, `--install`,
`--all`, `--services`, `--dry-run`).
