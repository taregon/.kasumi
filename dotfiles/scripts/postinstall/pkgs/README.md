# pkgs/ — grupos de paquetes del post-install

Cada archivo `NN-<grupo>.txt` es un grupo/categoría que
`../03-system.sh` puede instalar. El script sólo los **lee**; nunca
los reescribe.

## Formato

```
paquete # comentario para quien audita
```

- Sólo se lee el primer campo; todo lo que sigue a `#` es
  documentación y se conserva a propósito.
- Líneas vacías y líneas que empiezan con `#` se ignoran.
- La sangría inicial se ignora: `  waybar   # ...` y `waybar # ...`
  son el mismo paquete. Sangrar para alinear comentarios no rompe nada.
- El prefijo `NN-` define el orden de instalación en la instalación
  completa (gráficos y fuentes antes del compositor).
- La primera línea es `# vim: filetype=conf`, un modeline para que
  vim resalte los comentarios; es un comentario más y el parser la
  ignora. Al crear un grupo nuevo, cópiala para mantener el estilo.

## Tag `[AUR]`

Los paquetes que **sólo** existen en AUR llevan `# [AUR]` al inicio
del comentario (24 de 183 al día de hoy):

```
  swayfx    # [AUR] Gestor de ventanas Wayland con efectos y animaciones
```

Es parte del comentario, así que el parser no lo ve; sirve para auditar
sin consultar repos, y para saber qué grupos necesitan `paru`:

```
grep -n '\[AUR\]' pkgs/*.txt          # todos los AUR
./03-system.sh --check                # valida que sigan existiendo
```

Al añadir un paquete: si `pacman -Si <paquete>` falla y `paru -Si`
funciona, es AUR → pon el tag. Si un día migra a los repos, quítalo.

## Archivos con `_`

Los que empiezan con `_` **no se instalan**. Hoy sólo existe
`_pending-review.txt`, con dos tags:

- `[REVISAR]`: coste de dependencias alto o no compila hoy. Puede volver.
- `[DESCARTADO]`: sin consumidor real o redundante. Memoria de lo que se
  quitó y por qué.

```bash
grep -n '\[REVISAR\]'    pkgs/_pending-review.txt
grep -n '\[DESCARTADO\]' pkgs/_pending-review.txt
```

Para reactivar uno, muévelo al grupo que le corresponda.

## Añadir o quitar paquetes

1. Edita el `.txt` del grupo (una línea por paquete, con comentario).
2. Verifica nombres y duplicados: `../03-system.sh --check`
3. Revisa el coste real antes de aceptar algo pesado:
   `../03-system.sh --deps <grupo>` (marginal de dependencias
   nuevas; umbral en `DEPS_REVIEW_THRESHOLD`, por defecto 40).
4. Simula la instalación: `../03-system.sh --dry-run --install <grupo>`

## Criterio de clasificación

- Grupos pequeños y de una sola responsabilidad (4–13 paquetes).
- Preferir el paquete de los repos oficiales sobre su equivalente
  de AUR; AUR sólo cuando no hay alternativa en repos.
- Lo que arrastra un stack pesado (GHC, Qt6 completo, suites
  multimedia) va a `_pending-review.txt` hasta que se justifique.
