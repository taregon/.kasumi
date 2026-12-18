# KASUMI dotfiles

Dotdrop administra los archivos de configuración del usuario desde `dotfiles/` y
los despliega en `HOME`. Antes de operarlo, leer `kas-guides/dotdrop.md`. El
comando es el paquete AUR `dotdrop` (el repositorio ya no lleva submódulo); la
configuración propia vive en `config.yaml`, `actions.d/`, `dotfiles/` y
`kas-guides/`.

## Sistema

- Arch Linux; `pacman` gestiona paquetes oficiales y `paru` paquetes AUR o
  instalaciones mixtas. Las instalaciones de paquetes usan `--needed`. Preferir
  repos oficiales sobre AUR; AUR sólo cuando no hay equivalente.
- NVIDIA 580xx está en `IgnorePkg`. Actualizar esos paquetes únicamente con
  `dotfiles/scripts/helpers/kas-update-nvidia`, que compila el conjunto y lo
  instala en una sola transacción `pacman -U`.
- En Sway, preferir herramientas nativas de Wayland.
- `rofi` es el selector estándar.
- `systemctl --user` gestiona los servicios gráficos de sesión;
  `dotfiles/config/sway/config.d/00-environment.conf` importa las variables
  Wayland al entorno de usuario.

## Organización

- Solo lo que tiene orden de ejecución o carga lleva `NN-` de dos dígitos
  (pasos, fragmentos, grupos); lo que se llama por nombre va sin número.
- Los huecos son deliberados: insertar un elemento no renumera el resto.
- Nombres de acciones y comandos: verbo primero y objeto después, en inglés; la
  herramienta solo se nombra si es el método. El separador y el prefijo los fija
  cada carpeta.
- Términos técnicos: usar la voz inglesa asentada en la herramienta o el
  ecosistema.
- Los archivos `.old` son referencia de migración; preferir el equivalente
  activo cuando exista.

## Dónde viven las reglas

- La raíz enuncia hechos y políticas que valen para todo el repo: §Sistema,
  §Organización y la tabla de rutas.
- El estilo de una carpeta vive en su `AGENTS.md` y pertenece solo a esa
  carpeta. `<NN>-<verbo>-<objeto>.sh` es la convención de
  `scripts/postinstall/`.
- Las reglas se escriben con plantillas; un ejemplo ata el texto a un archivo o
  herramienta que cambia y se puede copiar literal.
- Redacción: frases directas, sin verborrea ni pleonasmos; describir lo que
  aplica y reservar la negación para límites reales.
- Si una carpeta gana reglas propias se le crea su `AGENTS.md`; la raíz solo la
  lista. Un dominio vive en su carpeta; la raíz enuncia políticas transversales.

## Rutas principales

| Tipo                    | Ruta                                                                                     |
| ----------------------- | ---------------------------------------------------------------------------------------- |
| Scripts bash            | `dotfiles/scripts/`, `dotfiles/config/*/scripts/`                                        |
| Helpers zsh             | `dotfiles/config/zsh/funcs/`                                                             |
| Ejecutables compartidos | `dotfiles/scripts/helpers/` → `~/.local/bin/kasumi/helpers/` (prefijo `kas-`, en `PATH`) |
