#!/usr/bin/env bash
# ┌──────────────────────────────────────────────────────────┐
#   Script: POST INSTALL ARCH
#   Descripción: Instala grupos de paquetes definidos en pkgs/*.txt
#   (un archivo = un grupo/categoría), usando pacman para los
#   paquetes de los repos oficiales y paru sólo para los de AUR.
#   Sistema: Arch Linux / Manjaro
#   Requiere: paru (sólo si algún grupo contiene paquetes AUR)
#
#   Uso:
#     ./03-system.sh                  menú interactivo
#     ./03-system.sh --list           lista grupos y tamaños
#     ./03-system.sh --check          auditoría: nombres inválidos
#     ./03-system.sh --deps           coste real de dependencias
#     ./03-system.sh --install GRUPO  instala un grupo (sin menú)
#     ./03-system.sh --all            instalación completa
#     ./03-system.sh --services       servicios + ajustes de sesión
#     ./03-system.sh --dry-run ...    sólo muestra, no instala
#
#   Mantenimiento: los paquetes viven en pkgs/*.txt. Este script
#   NUNCA reescribe esos archivos; sólo los lee y avisa de lo que
#   falta por instalar. Los archivos que empiezan con "_" no se
#   instalan (cuarentena: _cuarentena.txt).
# └──────────────────────────────────────────────────────────┘

# ╒════════════════════════════════════════════════════════════╕
# │                   CONFIGURACIÓN GENERAL                    │
# ╘════════════════════════════════════════════════════════════╛
set -euo pipefail

SCRIPT_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)
PKG_DIR="$SCRIPT_DIR/pkgs"

# Umbral de revisión de dependencias: paquetes marginales
# (únicos, no presentes ya en el sistema) que un paquete añade
# antes de considerarlo "demasiado" y mandarlo a la cuarentena (_cuarentena.txt).
DEPS_REVIEW_THRESHOLD="${DEPS_REVIEW_THRESHOLD:-40}"

C_STEP="\033[0;34m"   # blue
C_OK="\033[0;32m"     # green
C_ACTION="\033[0;33m" # yellow
C_ERR="\033[0;31m"    # red
C_RST="\033[0m"       # reset

DRY_RUN=0

# Elevación automática de privilegios:
# relanza con sudo si no es root.
# sudo NO puede venir en pkgs/: es la herramienta con la que se instala
# todo lo demás, así que si falta no hay forma de que este script lo
# instale (sería circular). Se comprueba y se aborta con un mensaje
# accionable; `base` no lo trae (shadow sólo da `su`) y paru también
# lo exige para AUR.
if [[ $EUID -ne 0 ]]; then
    if ! command -v sudo > /dev/null 2>&1; then
        echo "ERROR: sudo no está instalado y es necesario para elevar." >&2
        echo "  Instálalo primero:  pacman -S sudo   (como root)" >&2
        echo "  O ejecuta este script como root." >&2
        exit 1
    fi
    echo -e "${C_ACTION}  Elevando privilegios${C_RST}"
    exec sudo -- "$0" "$@"
fi

# Determina el usuario que inició la ejecución:
# - Usa SUDO_USER cuando el script fue invocado mediante sudo.
# - En caso contrario, utiliza el nombre del usuario efectivo actual.
real_user="${SUDO_USER:-$(id -un)}"

# Mantiene activa la sesión sudo mientras el script se ejecuta:
# - Lanza un proceso en segundo plano que renueva sudo cada 60s
# - Guarda el PID del proceso auxiliar
# - Al salir del script, mata el proceso para limpiar correctamente
(
    while true; do
        sudo -v
        sleep 60
    done
) > /dev/null 2>&1 &
readonly SUDO_KEEPALIVE_PID=$!
trap 'kill $SUDO_KEEPALIVE_PID 2>/dev/null' EXIT

# ─[ UTILIDADES ]──────────────────────────────────────────────
msg() { echo -e "${C_STEP}  $*${C_RST}"; }
ok() { echo -e "${C_OK}  $*${C_RST}"; }
warn() { echo -e "${C_ACTION}  $*${C_RST}"; }
err() { echo -e "${C_ERR}  $*${C_RST}" >&2; }

# Confirmación interactiva antes de aplicar cambios en el sistema
confirm() {
    local respuesta
    read -rp "¿Desea proceder? [s/N]: " respuesta
    [[ "$respuesta" =~ ^[sS]$ ]] || {
        warn "Cancelado"
        return 1
    }
}

# Inyecta XDG_RUNTIME_DIR para systemctl --user desde sudo
run_as_user() {
    local uid
    uid=$(id -u "$real_user")
    sudo -u "$real_user" \
        XDG_RUNTIME_DIR="/run/user/$uid" \
        systemctl --user "$@" 2> /dev/null
}

# Habilita e inicia servicio de usuario (systemctl --user no soporta --now)
enable_now_user() {
    run_as_user enable "$@"
    run_as_user start "$@"
}

# ─[ MOTOR DE GRUPOS ]─────────────────────────────────────────
# Un grupo es un archivo pkgs/<NN-nombre>.txt. Formato de línea:
#   paquete # comentario opcional para quien audita
# Se ignoran líneas vacías y líneas que empiezan con '#'.
#
# paru vs pacman en este script:
#  - De los 183 paquetes del conjunto, 148 están en repos oficiales
#    y 35 sólo en AUR. pacman basta para los primeros y es lo más
#    rápido y verificable; paru es obligatorio para el resto porque
#    resuelve dependencias AUR y sus versiones.
#  - Por eso no se usa "paru para todo": cada grupo se divide y se
#    instala con pacman (repo) y, si hace falta, con paru (AUR).
#  - paru rechaza AUR cuando corre como root, de ahí que se invoque
#    como el usuario real ($real_user) vía sudo -u.
#  - Si un grupo no tiene paquetes AUR, paru no se invoca (y el
#    script no lo exige).

group_path() { printf '%s/%s.txt' "$PKG_DIR" "$1"; }

# Grupos instalables (excluye los que empiezan con "_")
group_names() {
    local f
    for f in "$PKG_DIR"/[0-9]*.txt; do
        [[ -e $f ]] || continue
        basename "$f" .txt
    done
}

# Archivos en cuarentena (prefijo "_"): se consultan pero no se instalan
hold_names() {
    local f
    for f in "$PKG_DIR"/_*.txt; do
        [[ -e $f ]] || continue
        basename "$f" .txt
    done
}

# Nombre del grupo a partir del path
group_label() { basename "$1" .txt; }

# Lee los paquetes de un grupo, en el orden del archivo y sin
# duplicados (un duplicado dentro del grupo se ignora en silencio;
# `--check` lo reporta para limpiar el .txt).
read_group() {
    local file=$1 line pkg
    local -A visto=()
    [[ -r $file ]] || {
        err "grupo inexistente: $file"
        return 1
    }
    while IFS= read -r line || [[ -n $line ]]; do
        line=${line%%#*} # descarta el comentario
        read -r pkg _ <<< "$line" || true
        [[ -n ${pkg:-} ]] || continue
        [[ -n ${visto[$pkg]:-} ]] && continue
        visto["$pkg"]=1
        printf '%s\n' "$pkg"
    done < "$file"
}

is_installed() { pacman -Qq -- "$1" > /dev/null 2>&1; }
in_repo() { LC_ALL=C pacman -Si -- "$1" > /dev/null 2>&1; }
in_aur() { sudo -u "$real_user" paru -Si -- "$1" > /dev/null 2>&1; }

# Consulta por lotes a la API de AUR: una sola petición para todos
# los nombres (paru -Si hace una petición por paquete y la API
# limita la tasa). Imprime los nombres que existen en AUR.
# Devuelve error si no hay curl: el llamador decide el respaldo.
aur_batch_available() {
    command -v curl > /dev/null 2>&1 || return 1
    [[ $# -gt 0 ]] || return 0

    local url p args=()
    for p in "$@"; do args+=("arg[]=$p"); done
    url="https://aur.archlinux.org/rpc/v5/info?$(
        IFS='&'
        echo "${args[*]}"
    )"

    curl -fsS --max-time 20 "$url" 2> /dev/null \
        | tr ',' '\n' \
        | sed -n 's/.*"Name":"\([^"]*\)".*/\1/p' \
        | sort -u
}

# Nombres (de la lista dada) que existen en los repos oficiales.
# Una sola llamada a pacman: validar 190 paquetes uno a uno cuesta
# ~40s sólo en arranques del binario.
repo_available_batch() {
    [[ $# -gt 0 ]] || return 0
    LC_ALL=C pacman -Si "$@" 2> /dev/null | sed -n 's/^Name *: *//p' | sort -u
}

# Lista de paquetes ya instalados (una sola llamada)
installed_list() { pacman -Qq 2> /dev/null; }

# Clasifica los paquetes de un grupo: installed | repo | aur | missing
# Usa consultas por lotes: una para repos, una para AUR.
classify() {
    local -a all=() pend=() not_repo=()
    local -A repo_set=() aur_set=() inst_set=()
    local p name

    mapfile -t all < <(read_group "$1")
    [[ ${#all[@]} -gt 0 ]] || return 0

    # 1. instalados
    local inst_file
    inst_file=$(mktemp)
    installed_list > "$inst_file"
    while read -r name; do inst_set["$name"]=1; done < "$inst_file"
    rm -f "$inst_file"

    for p in "${all[@]}"; do
        [[ -n ${inst_set[$p]:-} ]] || pend+=("$p")
    done

    # 2. repos oficiales (lote)
    if [[ ${#pend[@]} -gt 0 ]]; then
        while read -r name; do repo_set["$name"]=1; done < <(repo_available_batch "${pend[@]}")
    fi

    # 3. AUR (lote; respaldo paquete a paquete si no hay curl)
    for p in "${pend[@]}"; do
        [[ -n ${repo_set[$p]:-} ]] || not_repo+=("$p")
    done
    if [[ ${#not_repo[@]} -gt 0 ]]; then
        local aur_file
        aur_file=$(mktemp)
        if aur_batch_available "${not_repo[@]}" > "$aur_file" 2> /dev/null; then
            while read -r name; do aur_set["$name"]=1; done < "$aur_file"
        else
            for name in "${not_repo[@]}"; do
                in_aur "$name" && aur_set["$name"]=1
            done
        fi
        rm -f "$aur_file"
    fi

    # 4. veredicto, en el orden del archivo
    for p in "${all[@]}"; do
        if [[ -n ${inst_set[$p]:-} ]]; then
            printf 'installed %s\n' "$p"
        elif [[ -n ${repo_set[$p]:-} ]]; then
            printf 'repo %s\n' "$p"
        elif [[ -n ${aur_set[$p]:-} ]]; then
            printf 'aur %s\n' "$p"
        else
            printf 'missing %s\n' "$p"
        fi
    done
}

# Instala los paquetes que faltan de un grupo.
# - pacman para repos oficiales, paru sólo para AUR.
# - --needed: si el grupo no aporta nada nuevo, no se hace nada.
# - Sólo informa de lo nuevo; nunca modifica los .txt.
install_group() {
    local name=$1 file plan
    file=$(group_path "$name")
    if [[ ! -r $file ]]; then
        err "grupo inexistente: $name"
        return 1
    fi

    plan=$(classify "$file") || {
        err "no se pudo clasificar el grupo $name"
        return 1
    }

    local -a repo_pkgs=() aur_pkgs=() missing_pkgs=()
    local state pkg n_inst=0
    while read -r state pkg; do
        case $state in
            installed) n_inst=$((n_inst + 1)) ;;
            repo) repo_pkgs+=("$pkg") ;;
            aur) aur_pkgs+=("$pkg") ;;
            missing) missing_pkgs+=("$pkg") ;;
            *) warn "estado desconocido para $pkg: $state" ;;
        esac
    done <<< "$plan"

    echo
    msg "Grupo: $name"
    printf '    ya instalados: %s\n' "$n_inst"

    if [[ ${#missing_pkgs[@]} -gt 0 ]]; then
        warn "Nombres que no existen en repos ni en AUR (se omiten):"
        printf '      %s\n' "${missing_pkgs[@]}"
    fi

    if [[ ${#repo_pkgs[@]} -eq 0 && ${#aur_pkgs[@]} -eq 0 ]]; then
        ok "Nada nuevo que instalar"
        return 0
    fi

    [[ ${#repo_pkgs[@]} -gt 0 ]] && printf '    repo (%s): %s\n' "${#repo_pkgs[@]}" "${repo_pkgs[*]}"
    [[ ${#aur_pkgs[@]} -gt 0 ]] && printf '    AUR  (%s): %s\n' "${#aur_pkgs[@]}" "${aur_pkgs[*]}"

    if ((DRY_RUN)); then
        warn "Modo simulación: no se instala nada"
        return 0
    fi

    confirm || return 0

    if [[ ${#repo_pkgs[@]} -gt 0 ]]; then
        pacman -S --needed --noconfirm "${repo_pkgs[@]}" \
            || {
                err "pacman falló en $name"; return 1
            }
    fi

    if [[ ${#aur_pkgs[@]} -gt 0 ]]; then
        # paru bloquea AUR como root: se ejecuta como el usuario real.
        # Si el script ya corría como root (login root, contenedor,
        # tty de rescate), no hay usuario real al que bajar y paru
        # fallaría sin explicar el motivo.
        if [[ $real_user == root ]]; then
            err "hay paquetes AUR en '$name' y paru no puede usarlos como root."
            err "Ejecuta el script con sudo desde tu usuario habitual."
            return 1
        fi
        sudo -u "$real_user" paru -S --needed --noconfirm "${aur_pkgs[@]}" \
            || {
                err "paru falló en $name"; return 1
            }
    fi

    ok "Grupo $name completado"
}

install_groups() {
    local g
    for g in "$@"; do
        install_group "$g" || return 1
    done
}

# ─[ AUDITORÍA ]──────────────────────────────────────────────
# Verifica que cada nombre exista en repo o AUR y que no haya
# duplicados entre grupos. Sólo informa: no corrige nada.
check_names() {
    local -a not_repo=() bad=() all_names=()
    local g p rc=0
    declare -A seen=()

    for g in $(group_names) $(hold_names); do
        [[ -r $(group_path "$g") ]] || continue
        while read -r p; do
            if [[ -n ${seen[$p]:-} ]]; then
                warn "duplicado: $p ($g y ${seen[$p]})"
            else
                seen["$p"]=$g
            fi
            all_names+=("$p")
        done < <(read_group "$(group_path "$g")")
    done

    # Una sola consulta a repos oficiales
    local -A repo_set=()
    if [[ ${#all_names[@]} -gt 0 ]]; then
        local name
        while read -r name; do repo_set["$name"]=1; done < <(repo_available_batch "${all_names[@]}")
        for p in "${all_names[@]}"; do
            [[ -n ${repo_set[$p]:-} ]] || not_repo+=("$p")
        done
    fi

    # Los que no están en repos se validan contra AUR en una sola consulta
    if [[ ${#not_repo[@]} -gt 0 ]]; then
        local -A in_aur_set=()
        local name
        if aur_batch_available "${not_repo[@]}" > /tmp/.aur_$$ 2> /dev/null; then
            while read -r name; do in_aur_set["$name"]=1; done < /tmp/.aur_$$
        else
            warn "Sin curl o sin red: validando AUR paquete por paquete"
            for name in "${not_repo[@]}"; do
                in_aur "$name" && in_aur_set["$name"]=1
            done
        fi
        rm -f /tmp/.aur_$$

        for p in "${not_repo[@]}"; do
            [[ -n ${in_aur_set[$p]:-} ]] || bad+=("$p (${seen[$p]})")
        done
    fi

    if [[ ${#bad[@]} -gt 0 ]]; then
        err "Nombres inexistentes:"
        printf '      %s\n' "${bad[@]}"
        rc=1
    else
        ok "Todos los nombres existen en repos oficiales o AUR"
    fi
    return "$rc"
}

# Coste real de dependencias: para cada paquete del conjunto dado
# calcula cuántos paquetes NUEVOS añade sobre lo ya instalado y
# sobre lo acumulado por los paquetes anteriores del conjunto.
# Ese marginal es la métrica útil en un sistema recién instalado;
# el total transitivo (pactree -u) sólo sirve de referencia.
#
# Nota: `pacman -S --print` únicamente lista los objetivos, no la
# cadena de dependencias; por eso se usa pactree (pacman-contrib).
deps_review() {
    if ! command -v pactree > /dev/null 2>&1; then
        err "pactree no disponible (instala pacman-contrib)"
        return 1
    fi

    local known
    known=$(mktemp)
    pacman -Qq > "$known"

    local g p closure marginal total
    for g in "$@"; do
        echo
        msg "Coste de dependencias: $g"
        while read -r p; do
            is_installed "$p" && continue
            if ! in_repo "$p"; then
                if in_aur "$p"; then
                    printf '    %-26s (AUR: sin análisis)\n' "$p"
                else
                    printf '    %-26s (no existe en repos ni AUR)\n' "$p"
                fi
                continue
            fi
            closure=$(pactree -s -u "$p" 2> /dev/null | tail -n +2 | sort -u)
            total=$(printf '%s\n' "$closure" | grep -c . || true)
            marginal=$(comm -23 <(printf '%s\n' "$closure") <(sort -u "$known") | grep -c . || true)
            printf '    %-26s +%-4s marginal %4s total\n' "$p" "$marginal" "$total"
            if ((marginal >= DEPS_REVIEW_THRESHOLD)); then
                warn "      ↑ supera el umbral ($DEPS_REVIEW_THRESHOLD): pendiente de revisión"
            fi
            sort -u "$known" <(printf '%s\n' "$closure") -o "$known"
        done < <(read_group "$(group_path "$g")")
    done
    rm -f "$known"
}

# ─[ PREPARACIÓN ]─────────────────────────────────────────────
# Verificación del entorno y condiciones previas de instalación
prepare_system() {
    msg "Sincronizando bases de datos"
    pacman -Sy || {
        warn "Error al sincronizar. Verifica conexión a Internet y DNS."
        return 1
    }

    msg "Verificando configuración de idioma y teclado"
    localectl status

    ok "Comprobando sincronización de reloj"
    timedatectl show | grep "NTPSynchronized=yes" &> /dev/null || { # esperado: NTP puede no estar sincronizado aún
        warn "NTP no sincronizado. Ejecuta: sudo timedatectl set-ntp true"
    }

    ok "Verificación del sistema completada"
}

update_mirror() {
    msg "Estableciendo los 20 mirrors más rápidos"
    pacman -S --needed --noconfirm reflector
    reflector --verbose --latest 20 --protocol https --sort rate --save /etc/pacman.d/mirrorlist
    pacman -Syy
    ok "Actualización de mirrors completada"
}

# paru sólo es necesario si algún grupo instalable contiene AUR
needs_paru() {
    local g p
    for g in $(group_names); do
        while read -r p; do
            in_repo "$p" && continue
            return 0
        done < <(read_group "$(group_path "$g")")
    done
    return 1
}

require_paru() {
    command -v paru > /dev/null 2>&1 && return 0
    warn "Paru no instalado (necesario para los paquetes AUR)."
    return 1
}
# ─[ SERVICIOS Y SESIÓN ]─────────────────────────────────────
# Se ejecutan al final, nunca justo después de instalar el paquete:
#  - en un sistema recién instalado, habilitar la red (iwd,
#    systemd-networkd, resolved) a mitad de la instalación puede
#    cortar la conexión y dejar el proceso a medias;
#  - los servicios de usuario necesitan sesión/XDG_RUNTIME_DIR,
#    que no existe mientras el script corre como root.
# Cada unidad se comprueba antes de habilitarla: si el paquete no
# está instalado (o la unidad no existe), se omite sin error.

unit_exists() {
    grep -q . < <(systemctl list-unit-files --no-legend -- "$1" 2> /dev/null)
}

unit_exists_user() {
    grep -q . < <(run_as_user list-unit-files --no-legend -- "$1")
}

enable_services() {
    local unit
    msg "Habilitando servicios de sistema"

    while read -r unit; do
        if ! unit_exists "$unit"; then
            warn "$unit: unidad no disponible (paquete no instalado), se omite"
            continue
        fi
        if ((DRY_RUN)); then
            warn "simulación: systemctl enable --now $unit"
            continue
        fi
        if systemctl enable --now "$unit"; then
            ok "$unit habilitado"
        else
            warn "$unit: no se pudo habilitar"
        fi
    done <<< "iwd.service
systemd-networkd.service
systemd-resolved.service
bluetooth.service
cronie.service"

    msg "Habilitando servicios de usuario"
    while read -r unit; do
        if ! unit_exists_user "$unit"; then
            warn "$unit: unidad de usuario no disponible, se omite"
            continue
        fi
        if ((DRY_RUN)); then
            warn "simulación: systemctl --user enable --now $unit"
            continue
        fi
        if enable_now_user "$unit"; then
            ok "$unit (usuario) habilitado"
        else
            warn "$unit: no se pudo habilitar"
        fi
    done <<< "ssh-agent.service
syncthing.service"

    # kas-update-dotdrop y kas-update-zinit: unidades propias, no de paquete
    # ni de dotdrop; sin este enlace el primer arranque en un sistema nuevo
    # nunca dispara los timers y el olvido es silencioso. Se enlazan desde el
    # repo (ya clonado en el home del usuario) a ~/.config/systemd/user/ y
    # se activa linger para que el manager de usuario corra sin sesión.
    # Decisión: un dominio por servicio/timer; enable + start de cada timer;
    # como OnBootSec ya venció, su primera ejecución ocurre al habilitarlo,
    # igual que en una sesión viva.
    local kasumi_home unit_file
    kasumi_home="$(getent passwd "$real_user" | cut -d: -f6)"
    for unit_file in kas-update-dotdrop.service kas-update-dotdrop.timer \
        kas-update-zinit.service kas-update-zinit.timer; do
        if ((DRY_RUN)); then
            warn "simulación: ln -sf ${kasumi_home}/.kasumi/dotfiles/config/systemd/user/${unit_file} ${kasumi_home}/.config/systemd/user/${unit_file}"
            continue
        fi
        sudo -u "$real_user" mkdir -p "${kasumi_home}/.config/systemd/user"
        sudo -u "$real_user" ln -sf "${kasumi_home}/.kasumi/dotfiles/config/systemd/user/${unit_file}" "${kasumi_home}/.config/systemd/user/${unit_file}"
    done
    if ((DRY_RUN)); then
        warn "simulación: systemctl --user daemon-reload && loginctl enable-linger ${real_user} && systemctl --user enable --now kas-update-dotdrop.timer kas-update-zinit.timer"
        return 0
    fi
    run_as_user daemon-reload && loginctl enable-linger "$real_user"
    for unit_file in kas-update-dotdrop.timer kas-update-zinit.timer; do
        if enable_now_user "$unit_file"; then
            ok "$unit_file (usuario) habilitado"
        else
            warn "$unit_file: no se pudo habilitar"
        fi
    done
}

# Ajustes de sesión que dependen de lo instalado:
# zsh como shell por defecto y grupos necesarios para waybar.
post_session() {
    if is_installed zsh; then
        local zsh_path
        zsh_path=$(command -v zsh)
        if [[ $(getent passwd "$real_user" | cut -d: -f7) != "$zsh_path" ]]; then
            if ((DRY_RUN)); then
                warn "simulación: chsh -s $zsh_path $real_user"
            else
                if sudo -u "$real_user" chsh -s "$zsh_path"; then
                    ok "Shell por defecto: zsh"
                else
                    warn "No se pudo cambiar la shell"
                fi
            fi
        else
            ok "Shell por defecto ya es zsh"
        fi
    else
        warn "zsh no instalado: se omite el cambio de shell"
    fi

    if ((DRY_RUN)); then
        warn "simulación: usermod -aG input,fuse $real_user"
        return 0
    fi

    # Grupo input (requerido por módulos de waybar: teclado/ratón)
    if getent group input > /dev/null; then
        if usermod -aG input "$real_user"; then
            ok "Grupo input: $real_user agregado"
        else
            warn "No se pudo agregar $real_user al grupo input"
        fi
    fi

    # Verificar que el grupo fuse exista (crear si no, -f ignora si ya existe)
    groupadd -f fuse
    if usermod -aG fuse "$real_user"; then
        ok "Grupo fuse: $real_user agregado"
    else
        warn "No se pudo agregar $real_user al grupo fuse"
    fi

    warn "Reinicia la sesión para aplicar shell y grupos"
}

# ─[ PERFILES ]───────────────────────────────────────────────
# Un perfil es una lista ordenada de grupos (el orden importa:
# gráficos y fuentes antes que el compositor).

# Escritorio Wayland mínimo usable: sin esto el sistema queda en
# consola, inútil como escritorio.
PROFILE_DESKTOP=(
    10-base
    30-graphics
    32-audio
    50-fonts-base
    40-sway
    42-shell-desktop
    44-wayland-tools
    70-shell-cli
    80-files-gui
    98-browser
)

# Instalación completa: todos los grupos numéricos, en orden.
profile_all() { group_names; }

run_desktop() {
    prepare_system || return 1
    update_mirror
    needs_paru && require_paru || true
    install_groups "${PROFILE_DESKTOP[@]}" || return 1
    ok "Escritorio Wayland listo"
    enable_services
    post_session
}

run_all() {
    prepare_system || return 1
    update_mirror
    needs_paru && require_paru || true
    mapfile -t grupos < <(profile_all)
    install_groups "${grupos[@]}" || return 1
    ok "Instalación completa"
    enable_services
    post_session
}

# ─[ MENÚ ]──────────────────────────────────────────────────
# Menú reducido a las acciones de alto impacto. La instalación
# fino por grupo está en la opción 4.
show_menu() {
    echo
    echo -e "${C_STEP} = = = Instalador de paquetes (pacman + paru) = = =${C_RST}"
    echo -e "${C_ACTION}1)${C_RST} Preparar sistema ${C_STEP}(sync + mirrors; obligatorio)${C_RST}"
    echo -e "${C_ACTION}2)${C_RST} Escritorio Wayland ${C_STEP}(mínimo usable)${C_RST}"
    echo -e "${C_ACTION}3)${C_RST} Instalación completa ${C_STEP}(todos los grupos)${C_RST}"
    echo -e "${C_ACTION}4)${C_RST} Instalar grupo(s) concretos"
    echo -e "${C_ACTION}5)${C_RST} Auditoría ${C_STEP}(nombres y dependencias)${C_RST}"
    echo -e "${C_ACTION}6)${C_RST} Servicios y sesión ${C_STEP}(post-instalación)${C_RST}"
    echo -e "${C_ACTION}0)${C_RST} Salir"
    echo
}

show_groups() {
    local g n
    msg "Grupos disponibles (pkgs/*.txt):"
    for g in $(group_names); do
        n=$(read_group "$(group_path "$g")" | grep -c . || true)
        printf '    %-22s %s paquetes\n' "$g" "$n"
    done
    for g in $(hold_names); do
        n=$(read_group "$PKG_DIR/$g.txt" | grep -c . || true)
        printf '    %-22s %s paquetes (no se instala)\n' "$g" "$n"
    done
}

select_groups() {
    show_groups
    echo
    read -rp "Grupo(s) a instalar (separados por espacio): " -a elegidos
    [[ ${#elegidos[@]} -gt 0 ]] || return 1

    local g
    for g in "${elegidos[@]}"; do
        if [[ ! -r $(group_path "$g") ]]; then
            err "grupo inexistente: $g"
            return 1
        fi
    done
    install_groups "${elegidos[@]}"
}

usage() {
    sed -n '2,/^# └/p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,2\}//'
}

main() {
    case ${1:-} in
        --list)
            show_groups
            return 0
            ;;
        --check)
            check_names
            return $?
            ;;
        --deps)
            shift
            if [[ $# -gt 0 ]]; then
                deps_review "$@"
            else
                mapfile -t __g < <(group_names)
                deps_review "${__g[@]}"
            fi
            return 0
            ;;
        --install)
            shift
            [[ $# -gt 0 ]] || {
                err "falta el nombre del grupo"; return 1
            }
            install_groups "$@"
            return $?
            ;;
        --all)
            run_all
            return $?
            ;;
        --services)
            enable_services
            post_session
            return 0
            ;;
        --dry-run)
            DRY_RUN=1
            shift
            main "$@"
            return $?
            ;;
        --help | -h)
            usage
            return 0
            ;;
        "")
            ;;
        *)
            err "opción desconocida: $1"
            usage
            return 1
            ;;
    esac

    while true; do
        show_menu
        read -rp "Seleccione una opción: " opcion
        case "$opcion" in
            1)
                confirm && {
                    prepare_system || continue
                    update_mirror
                }
                ;;
            2) run_desktop || true ;;
            3) run_all || true ;;
            4) select_groups || true ;;
            5)
                check_names || true
                mapfile -t __g < <(group_names)
                deps_review "${__g[@]}"
                ;;
            6)
                enable_services
                post_session
                ;;
            0)
                echo "Saliendo..."
                break
                ;;
            *)
                echo "Opción inválida."
                sleep 1
                ;;
        esac
        echo
        read -rp "Presione Enter para volver al menú principal..."
    done
}

main "$@"
