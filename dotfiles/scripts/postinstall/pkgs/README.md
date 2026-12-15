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
- El prefijo `NN-` define el orden de instalación en la instalación
  completa (gráficos y fuentes antes del compositor).

## Archivos con `_`

Los que empiezan con `_` **no se instalan**. Hoy sólo existe
`_pending-review.txt`: paquetes retirados del flujo por coste de
dependencias. Para reactivar uno, muévelo al grupo que le
corresponda.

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
