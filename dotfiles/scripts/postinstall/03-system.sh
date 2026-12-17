#!/usr/bin/env bash
# 03-system.sh: instala grupos de paquetes definidos en pkgs/*.txt con pacman y paru.
# Alcance: lee NN-*.txt sin reescribirlos; valida la cuarentena _*.txt sin instalarla.
# Perfil: desktop. Requisitos: sudo para elevar, paru solo si hay paquetes AUR.

# ── Guarda de intérprete (INT-09) ──
# Va antes de `set -euo pipefail` y usa solo sintaxis que zsh también parsea,
# para dar un mensaje claro ante `zsh script.sh` o `source script.sh` desde
# zsh. `return … || exit` evita cerrar la terminal si alguien lo sourcea.
# Piso 5.2: Arch 5.3, Debian 12 5.2.15, Debian 13 5.2.37 y Ubuntu 24.04 5.2.21
# lo cumplen; Ubuntu 22.04 (5.1) no. 5.2 también fija la semántica de `&` en
# `${v/pat/rep}` (patsub_replacement). Súbelo solo por una función que uses.
if [ -z "${BASH_VERSION:-}" ]; then
    printf '>>FAIL %s requiere bash; invocado con otro intérprete.\n' "$0" >&2
    # SC2317 es falso positivo: al ejecutar el script `return` falla y `exit 1`
    # se alcanza; al sourcearlo gana `return`.
    # shellcheck disable=SC2317
    return 1 2> /dev/null || exit 1
fi
if ((BASH_VERSINFO[0] * 100 + BASH_VERSINFO[1] < 502)); then
    printf '>>FAIL %s requiere bash >= 5.2; en uso %s.\n' "${0##*/}" "$BASH_VERSION" >&2
    # Mismo falso positivo SC2317 que en la guarda de intérprete.
    # shellcheck disable=SC2317
    return 1 2> /dev/null || exit 1
fi

set -euo pipefail

# ╒══════════════════════════════════════════════════════════╕
# │                  CONFIGURACIÓN GENERAL                   │
# ╘══════════════════════════════════════════════════════════╛
SCRIPT_NAME="${0##*/}"
SCRIPT_DIR="$(dirname -- "$(readlink -f -- "${BASH_SOURCE[0]}")")"
readonly SCRIPT_NAME SCRIPT_DIR
readonly PKG_DIR="${SCRIPT_DIR}/pkgs"

# Umbral de revisión de dependencias: paquetes marginales (únicos, no
# presentes ya en el sistema) que un paquete añade antes de mandarlo a la
# cuarentena (_cuarentena.txt). Política del repositorio, no del sistema.
readonly DEPS_REVIEW_THRESHOLD="${DEPS_REVIEW_THRESHOLD:-40}"

# Límites externos con origen declarado.
readonly AUR_RPC_INFO_URL='https://aur.archlinux.org/rpc/v5/info'
readonly AUR_RPC_TIMEOUT_SECONDS=20         # evita colgar --check sin red
readonly SUDO_KEEPALIVE_INTERVAL_SECONDS=60 # renueva la credencial antes de expirar
readonly REFLECTOR_MIRROR_COUNT=20          # mirrors pedidos al generar la lista
readonly MENU_INVALID_DELAY_SECONDS=1       # pausa para leer el aviso de opción inválida

# Servicios de sistema que se habilitan al final, nunca en mitad de la
# instalación: habilitar la red antes de tiempo puede cortar la conexión.
readonly -a SYSTEM_SERVICES=(
    iwd.service
    systemd-networkd.service
    systemd-resolved.service
    bluetooth.service
    cronie.service
)

# Servicios de usuario que requieren una sesión y XDG_RUNTIME_DIR.
readonly -a USER_SERVICES=(
    ssh-agent.service
    syncthing.service
)

# Unidades propias del repositorio: sin estos enlaces el primer arranque no
# dispara los timers y el olvido es silencioso.
readonly -a KASUMI_USER_UNITS=(
    kas-update-dotdrop.service
    kas-update-dotdrop.timer
    kas-update-zinit.service
    kas-update-zinit.timer
)
readonly -a KASUMI_TIMERS=(
    kas-update-dotdrop.timer
    kas-update-zinit.timer
)

# Escritorio Wayland mínimo usable: el orden importa porque gráficos y
# fuentes deben existir antes que el compositor.
readonly -a PROFILE_DESKTOP=(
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

# Colores solo cuando stdout es un terminal; sin tty se declaran vacíos y el
# formato de nivel no cambia.
if [[ -t 1 ]]; then
    readonly C_BLU=$'\033[0;34m' C_YEL=$'\033[0;33m' C_GRN=$'\033[0;32m' \
        C_RED=$'\033[0;31m' C_RST=$'\033[0m'
else
    readonly C_BLU='' C_YEL='' C_GRN='' C_RED='' C_RST=''
fi

# Estado mutable del proceso.
dry_run=0
real_user=''
work_dir=''
sudo_keepalive_pid=''

# ╒══════════════════════════════════════════════════════════╕
# │                    SALIDA DE NIVELES                     │
# ╘══════════════════════════════════════════════════════════╛
emit_step() { printf '%s>>STEP %s%s\n' "$C_BLU" "$*" "$C_RST"; }
emit_info() { printf '%s>>INFO %s%s\n' "$C_BLU" "$*" "$C_RST"; }
emit_pass() { printf '%s>>PASS %s%s\n' "$C_GRN" "$*" "$C_RST"; }
emit_skip() { printf '%s>>SKIP %s%s\n' "$C_BLU" "$*" "$C_RST"; }
emit_warn() { printf '%s>>WARN %s%s\n' "$C_YEL" "$*" "$C_RST" >&2; }
emit_fail() { printf '%s>>FAIL %s%s\n' "$C_RED" "$*" "$C_RST" >&2; }
emit_item_pass() { printf '   ~> PASS %s\n' "$*"; }
emit_item_fail() { printf '   ~> FAIL %s\n' "$*"; }
emit_item_info() { printf '   ~> INFO %s\n' "$*"; }

ui_confirm() {
    local answer
    emit_info 'Confirmar aplicación de cambios al sistema'
    printf '   > ¿Desea proceder? [s/N]: ' >&2
    if ! IFS= read -r answer; then
        emit_info 'Entrada cerrada; operación cancelada'
        return 1
    fi
    case "$answer" in
        s | S | si | sí | y | Y | yes | YES) return 0 ;;
        *)
            emit_info 'Operación cancelada'
            return 1
            ;;
    esac
}

ui_usage() {
    printf '%s>>HELP Uso: %s [--dry-run] <modo> [grupo...]%s\n' \
        "$C_BLU" "$SCRIPT_NAME" "$C_RST"
    printf '  :: Modos\n'
    printf '      --list               lista grupos y tamaños\n'
    printf '      --check              audita nombres y duplicados\n'
    printf '      --deps [grupo...]    mide coste marginal (defecto: todos)\n'
    printf '      --install grupo...   instala los grupos indicados\n'
    printf '      --all                instala todos los grupos numerados\n'
    printf '      --services           habilita servicios y ajusta sesión\n'
    printf '      (sin modo)           abre el menú interactivo\n'
    printf '  :: Opciones\n'
    printf '      --dry-run            solo muestra (defecto: desactivado)\n'
    printf '      -h, --help           muestra esta ayuda\n'
    printf '  :: Requisitos\n'
    printf '      sudo                 necesario para elevar privilegios\n'
    printf '      paru                 solo si hay paquetes AUR\n'
}

# ╒══════════════════════════════════════════════════════════╕
# │                  PRIVILEGIOS Y USUARIO                   │
# ╘══════════════════════════════════════════════════════════╛
# sudo no puede venir en pkgs/: es la herramienta con la que se instala todo
# lo demás y paru también lo exige para AUR. Si falta, se aborta con una
# salida accionable en lugar de intentar instalarlo (sería circular).
priv_require_root() {
    if ((EUID == 0)); then
        return 0
    fi
    if ! command -v sudo > /dev/null 2>&1; then
        emit_fail 'sudo no está instalado y es necesario para elevar privilegios.'
        printf '   Instálalo como root: pacman -S sudo; o ejecuta este script como root.\n' >&2
        return 1
    fi
    emit_info 'Elevando privilegios con sudo'
    exec sudo -- "$0" "$@"
}

priv_keepalive_start() {
    (
        while true; do
            sudo -v
            sleep "$SUDO_KEEPALIVE_INTERVAL_SECONDS"
        done
    ) > /dev/null 2>&1 &
    sudo_keepalive_pid=$!
    return 0
}

priv_keepalive_stop() {
    if [[ -n ${sudo_keepalive_pid:-} ]]; then
        kill "$sudo_keepalive_pid" 2> /dev/null || true # el proceso ya terminó
    fi
    return 0
}

priv_user_home() {
    local user_name="$1" passwd_entry
    if ! passwd_entry=$(getent passwd "$user_name"); then
        return 1
    fi
    [[ -n $passwd_entry ]] || return 1
    passwd_entry=${passwd_entry%:*}
    printf '%s\n' "${passwd_entry##*:}"
}

priv_user_shell() {
    local user_name="$1" passwd_entry
    if ! passwd_entry=$(getent passwd "$user_name"); then
        return 1
    fi
    [[ -n $passwd_entry ]] || return 1
    printf '%s\n' "${passwd_entry##*:}"
}

cleanup() {
    if [[ -n ${work_dir:-} && -d ${work_dir:-} ]]; then
        rm -rf -- "${work_dir:?}"
    fi
    priv_keepalive_stop
    return 0
}

# ╒══════════════════════════════════════════════════════════╕
# │                    ARCHIVOS DE GRUPOS                    │
# ╘══════════════════════════════════════════════════════════╛
# Un grupo es pkgs/NN-nombre.txt. Cada línea útil es `paquete # comentario`;
# solo se lee el primer campo. Los archivos _*.txt son cuarentena: se validan
# pero no se instalan.
group_path() { printf '%s/%s.txt\n' "$PKG_DIR" "$1"; }

group_names() {
    local group_file
    for group_file in "$PKG_DIR"/[0-9]*.txt; do
        [[ -e $group_file ]] || continue
        group_file=${group_file##*/}
        printf '%s\n' "${group_file%.txt}"
    done
}

group_hold_names() {
    local group_file
    for group_file in "$PKG_DIR"/_*.txt; do
        [[ -e $group_file ]] || continue
        group_file=${group_file##*/}
        printf '%s\n' "${group_file%.txt}"
    done
}

group_read() {
    local group_file="$1" line package_name
    local -A seen_packages=()
    if [[ ! -r $group_file ]]; then
        emit_fail "grupo inexistente: ${group_file}."
        return 1
    fi
    while IFS= read -r line || [[ -n $line ]]; do
        line=${line%%#*}
        read -r package_name _ <<< "$line" || true # línea vacía o solo espacios
        [[ -n ${package_name:-} ]] || continue
        if [[ -n ${seen_packages[$package_name]:-} ]]; then
            continue
        fi
        seen_packages["$package_name"]=1
        printf '%s\n' "$package_name"
    done < "$group_file"
    return 0
}

group_show() {
    local group_name package_count
    local -a group_list=() package_list=()
    emit_step 'Listar grupos disponibles en pkgs/*.txt'
    mapfile -t group_list < <(group_names)
    for group_name in "${group_list[@]}"; do
        mapfile -t package_list < <(group_read "$(group_path "$group_name")")
        package_count=${#package_list[@]}
        printf '    %-22s %s paquetes\n' "$group_name" "$package_count"
    done
    mapfile -t group_list < <(group_hold_names)
    for group_name in "${group_list[@]}"; do
        mapfile -t package_list < <(group_read "$(group_path "$group_name")")
        package_count=${#package_list[@]}
        printf '    %-22s %s paquetes (no se instala)\n' "$group_name" "$package_count"
    done
    return 0
}

group_select() {
    local group_name
    local -a selected_groups=()
    group_show
    printf '\n   > Grupos a instalar (separados por espacio): '
    if ! read -r -a selected_groups; then
        return 1
    fi
    ((${#selected_groups[@]} > 0)) || return 1
    for group_name in "${selected_groups[@]}"; do
        if [[ ! -r $(group_path "$group_name") ]]; then
            emit_fail "grupo inexistente: ${group_name}."
            return 1
        fi
    done
    group_install_batch "${selected_groups[@]}"
}

# ╒══════════════════════════════════════════════════════════╕
# │                   CONSULTA DE PAQUETES                   │
# ╘══════════════════════════════════════════════════════════╛
pkg_is_installed() { pacman -Qq -- "$1" > /dev/null 2>&1; }
pkg_in_repo() { LC_ALL=C pacman -Si -- "$1" > /dev/null 2>&1; }
pkg_in_aur() { sudo -u "$real_user" paru -Si -- "$1" > /dev/null 2>&1; }
pkg_installed_list() { pacman -Qq 2> /dev/null; }

# Consulta por lotes a la API de AUR: una sola petición para todos los nombres
# (paru -Si hace una petición por paquete y la API limita la tasa). Imprime los
# nombres que existen en AUR; el llamador decide el respaldo si falta curl.
pkg_aur_batch_available() {
    [[ $# -gt 0 ]] || return 0
    command -v curl > /dev/null 2>&1 || return 1

    local aur_url query_parameter
    local -a query_parameters=()
    for query_parameter in "$@"; do
        query_parameters+=("arg[]=${query_parameter}")
    done
    aur_url="${AUR_RPC_INFO_URL}?$(
        IFS='&'
        printf '%s' "${query_parameters[*]}"
    )"

    curl -fsS --max-time "$AUR_RPC_TIMEOUT_SECONDS" "$aur_url" 2> /dev/null \
        | tr ',' '\n' \
        | sed -n 's/.*"Name":"\([^"]*\)".*/\1/p' \
        | sort -u
}

# Nombres (de la lista dada) que existen en los repos oficiales. Una sola
# llamada a pacman evita ~40 s de arranques al validar cientos de paquetes.
pkg_repo_batch_available() {
    [[ $# -gt 0 ]] || return 0
    LC_ALL=C pacman -Si "$@" 2> /dev/null | sed -n 's/^Name *: *//p' | sort -u
}

# Clasifica los paquetes de un grupo en installed, repo, aur o missing. Usa
# consultas por lotes: una para repos oficiales y una para AUR.
pkg_classify() {
    local group_file="$1" package_name aur_listing
    local -a all_packages=() pending_packages=() not_in_repo=()
    local -A installed_set=() repo_set=() aur_set=()

    mapfile -t all_packages < <(group_read "$group_file")
    ((${#all_packages[@]} > 0)) || return 0

    while IFS= read -r package_name; do
        installed_set["$package_name"]=1
    done < <(pkg_installed_list)

    for package_name in "${all_packages[@]}"; do
        if [[ -z ${installed_set[$package_name]:-} ]]; then
            pending_packages+=("$package_name")
        fi
    done

    if ((${#pending_packages[@]} > 0)); then
        while IFS= read -r package_name; do
            repo_set["$package_name"]=1
        done < <(pkg_repo_batch_available "${pending_packages[@]}")
    fi

    for package_name in "${pending_packages[@]}"; do
        if [[ -z ${repo_set[$package_name]:-} ]]; then
            not_in_repo+=("$package_name")
        fi
    done

    if ((${#not_in_repo[@]} > 0)); then
        if aur_listing=$(pkg_aur_batch_available "${not_in_repo[@]}" 2> /dev/null); then
            while IFS= read -r package_name; do
                if [[ -n $package_name ]]; then
                    aur_set["$package_name"]=1
                fi
            done <<< "$aur_listing"
        else
            for package_name in "${not_in_repo[@]}"; do
                if pkg_in_aur "$package_name"; then
                    aur_set["$package_name"]=1
                fi
            done
        fi
    fi

    for package_name in "${all_packages[@]}"; do
        if [[ -n ${installed_set[$package_name]:-} ]]; then
            printf 'installed %s\n' "$package_name"
        elif [[ -n ${repo_set[$package_name]:-} ]]; then
            printf 'repo %s\n' "$package_name"
        elif [[ -n ${aur_set[$package_name]:-} ]]; then
            printf 'aur %s\n' "$package_name"
        else
            printf 'missing %s\n' "$package_name"
        fi
    done
    return 0
}

# paru solo es necesario si algún grupo instalable contiene paquetes AUR.
pkg_needs_paru() {
    local group_name package_name
    local -a group_list=() package_list=()
    mapfile -t group_list < <(group_names)
    for group_name in "${group_list[@]}"; do
        mapfile -t package_list < <(group_read "$(group_path "$group_name")")
        for package_name in "${package_list[@]}"; do
            if ! pkg_in_repo "$package_name"; then
                return 0
            fi
        done
    done
    return 1
}

pkg_require_paru() {
    if command -v paru > /dev/null 2>&1; then
        return 0
    fi
    emit_warn 'Paru no está instalado; los paquetes AUR no se podrán instalar.'
    return 1
}

# ╒══════════════════════════════════════════════════════════╕
# │                  INSTALACIÓN DE GRUPOS                   │
# ╘══════════════════════════════════════════════════════════╛
# pacman instala repos oficiales; paru solo AUR, porque resuelve sus
# dependencias y versiones. --needed evita reinstalar, y los .txt nunca se
# modifican: este script solo informa de lo que falta.
group_install() {
    local group_name="$1" group_file plan state package_name installed_count=0
    local -a repo_packages=() aur_packages=() missing_packages=()

    group_file=$(group_path "$group_name")
    if [[ ! -r $group_file ]]; then
        emit_fail "grupo inexistente: ${group_name}."
        return 1
    fi
    if ! plan=$(pkg_classify "$group_file"); then
        emit_fail "no se pudo clasificar el grupo ${group_name}."
        return 1
    fi

    while read -r state package_name; do
        [[ -n ${state:-} ]] || continue
        case "$state" in
            installed) installed_count=$((installed_count + 1)) ;;
            repo) repo_packages+=("$package_name") ;;
            aur) aur_packages+=("$package_name") ;;
            missing) missing_packages+=("$package_name") ;;
            *) emit_warn "estado desconocido para ${package_name}: ${state}." ;;
        esac
    done <<< "$plan"

    emit_step "Instalar grupo ${group_name}"
    printf '    ya instalados: %s\n' "$installed_count"

    if ((${#missing_packages[@]} > 0)); then
        emit_warn 'Nombres inexistentes en repos oficiales y AUR (se omiten):'
        printf '      %s\n' "${missing_packages[@]}" >&2
    fi

    if ((${#repo_packages[@]} == 0 && ${#aur_packages[@]} == 0)); then
        emit_skip 'Nada nuevo que instalar'
        return 0
    fi

    if ((${#repo_packages[@]} > 0)); then
        printf '    repos oficiales (%s): %s\n' \
            "${#repo_packages[@]}" "${repo_packages[*]}"
    fi
    if ((${#aur_packages[@]} > 0)); then
        printf '    AUR             (%s): %s\n' \
            "${#aur_packages[@]}" "${aur_packages[*]}"
    fi

    if ((dry_run)); then
        emit_info 'Simulación activa: no se instala ningún paquete'
        return 0
    fi

    ui_confirm || return 0

    if ((${#repo_packages[@]} > 0)); then
        if ! pacman -S --needed --noconfirm "${repo_packages[@]}"; then
            emit_fail "pacman falló al instalar el grupo ${group_name}."
            return 1
        fi
    fi

    if ((${#aur_packages[@]} > 0)); then
        # paru bloquea AUR como root: si el script ya corría como root no hay
        # usuario real al que bajar y paru fallaría sin explicar el motivo.
        if [[ $real_user == root ]]; then
            emit_fail "hay paquetes AUR en ${group_name} y paru no puede usarlos como root."
            printf '   Ejecuta el script con sudo desde tu usuario habitual.\n' >&2
            return 1
        fi
        if ! sudo -u "$real_user" paru -S --needed --noconfirm "${aur_packages[@]}"; then
            emit_fail "paru falló al instalar el grupo ${group_name}."
            return 1
        fi
    fi

    emit_pass "Grupo ${group_name} completado"
    return 0
}

group_install_batch() {
    local group_name
    for group_name in "$@"; do
        group_install "$group_name" || return 1
    done
    return 0
}

# ╒══════════════════════════════════════════════════════════╕
# │                        AUDITORÍA                         │
# ╘══════════════════════════════════════════════════════════╛
# Verifica que cada nombre exista en repos oficiales o AUR y que no haya
# duplicados entre grupos. Solo informa: no corrige archivos.
audit_names() {
    local group_name package_name aur_listing
    local return_code=0
    local -a installable_groups=() hold_groups=() all_packages=() not_in_repo=() invalid_packages=()
    local -A owner_by_package=() repo_set=() aur_set=()

    mapfile -t installable_groups < <(group_names)
    mapfile -t hold_groups < <(group_hold_names)

    for group_name in "${installable_groups[@]}" "${hold_groups[@]}"; do
        while IFS= read -r package_name; do
            if [[ -n ${owner_by_package[$package_name]:-} ]]; then
                emit_warn "duplicado: ${package_name} en ${group_name} y ${owner_by_package[$package_name]}."
            else
                owner_by_package["$package_name"]=$group_name
            fi
            all_packages+=("$package_name")
        done < <(group_read "$(group_path "$group_name")")
    done

    if ((${#all_packages[@]} > 0)); then
        while IFS= read -r package_name; do
            repo_set["$package_name"]=1
        done < <(pkg_repo_batch_available "${all_packages[@]}")
        for package_name in "${all_packages[@]}"; do
            if [[ -z ${repo_set[$package_name]:-} ]]; then
                not_in_repo+=("$package_name")
            fi
        done
    fi

    if ((${#not_in_repo[@]} > 0)); then
        if aur_listing=$(pkg_aur_batch_available "${not_in_repo[@]}" 2> /dev/null); then
            while IFS= read -r package_name; do
                if [[ -n $package_name ]]; then
                    aur_set["$package_name"]=1
                fi
            done <<< "$aur_listing"
        else
            emit_warn 'Sin curl o sin red: validar AUR paquete por paquete'
            for package_name in "${not_in_repo[@]}"; do
                if pkg_in_aur "$package_name"; then
                    aur_set["$package_name"]=1
                fi
            done
        fi

        for package_name in "${not_in_repo[@]}"; do
            if [[ -z ${aur_set[$package_name]:-} ]]; then
                invalid_packages+=("${package_name} (${owner_by_package[$package_name]})")
            fi
        done
    fi

    if ((${#invalid_packages[@]} > 0)); then
        emit_fail 'Nombres inexistentes en repos oficiales y AUR:'
        printf '      %s\n' "${invalid_packages[@]}" >&2
        return_code=1
    else
        emit_pass 'Todos los nombres existen en repos oficiales o AUR'
    fi
    return "$return_code"
}

# Coste real de dependencias: calcula cuántos paquetes nuevos añade cada
# paquete sobre lo ya instalado y sobre lo acumulado por el grupo. Ese
# marginal es la métrica útil en un sistema recién instalado; el total
# transitivo solo sirve de referencia. Se usa pactree porque `pacman -S
# --print` lista objetivos, no la cadena de dependencias.
audit_dependencies() {
    local group_name package_name dependency_closure marginal_total transitive_total
    local not_installed_total
    local known_packages_file="${work_dir}/known-packages"
    local -a package_list=()

    if ! command -v pactree > /dev/null 2>&1; then
        emit_fail 'pactree no está disponible.'
        printf '   Instálalo con: pacman -S pacman-contrib\n' >&2
        return 1
    fi

    pkg_installed_list > "$known_packages_file"

    for group_name in "$@"; do
        emit_step "Medir coste de dependencias del grupo ${group_name}"
        mapfile -t package_list < <(group_read "$(group_path "$group_name")")
        not_installed_total=0
        for package_name in "${package_list[@]}"; do
            if pkg_is_installed "$package_name"; then
                continue
            fi
            not_installed_total=$((not_installed_total + 1))
            if ! pkg_in_repo "$package_name"; then
                if pkg_in_aur "$package_name"; then
                    printf '    %-26s (AUR: sin análisis)\n' "$package_name"
                else
                    printf '    %-26s (no existe en repos oficiales ni AUR)\n' "$package_name"
                fi
                continue
            fi
            dependency_closure=$(pactree -s -u "$package_name" 2> /dev/null | tail -n +2 | sort -u)
            transitive_total=$(printf '%s\n' "$dependency_closure" | grep -c . || true) # vacío = 0
            marginal_total=$(comm -23 <(printf '%s\n' "$dependency_closure") \
                <(sort -u "$known_packages_file") | grep -c . || true) # vacío = 0
            printf '    %-26s +%-4s marginal %4s total\n' \
                "$package_name" "$marginal_total" "$transitive_total"
            if ((marginal_total >= DEPS_REVIEW_THRESHOLD)); then
                emit_warn "El paquete ${package_name} supera el umbral de dependencias (${DEPS_REVIEW_THRESHOLD}): pendiente de revisión."
            fi
            sort -u "$known_packages_file" <(printf '%s\n' "$dependency_closure") -o "$known_packages_file"
        done
        # Un grupo vacío no tiene paquetes pendientes, pero tampoco está completo.
        if ((not_installed_total == 0 && ${#package_list[@]} > 0)); then
            printf '    sin paquetes pendientes\n'
        fi
    done
    return 0
}

# ╒══════════════════════════════════════════════════════════╕
# │                 PREPARACIÓN DEL SISTEMA                  │
# ╘══════════════════════════════════════════════════════════╛
system_prepare() {
    local ntp_status
    if ((dry_run)); then
        emit_info 'Simulación activa: no se sincronizan las bases de datos'
        return 0
    fi

    emit_step 'Sincronizar bases de datos de pacman'
    if ! pacman -Sy; then
        emit_warn 'No se pudo sincronizar pacman; verifica conexión a Internet y DNS.'
        return 1
    fi

    emit_step 'Verificar configuración de idioma y teclado'
    localectl status

    ntp_status=$(timedatectl show 2> /dev/null || true) # fallo = no sincronizado
    if [[ $ntp_status == *NTPSynchronized=yes* ]]; then
        emit_pass 'Reloj del sistema sincronizado por NTP'
    else
        emit_warn 'NTP no sincronizado; ejecuta: sudo timedatectl set-ntp true'
    fi

    emit_pass 'Verificación del sistema completada'
    return 0
}

system_update_mirrors() {
    if ((dry_run)); then
        emit_info 'Simulación activa: no se actualiza la lista de mirrors'
        return 0
    fi

    emit_step "Instalar reflector y seleccionar los ${REFLECTOR_MIRROR_COUNT} mirrors más rápidos"
    if ! pacman -S --needed --noconfirm reflector; then
        emit_fail 'No se pudo instalar reflector.'
        return 1
    fi
    if ! reflector --verbose --latest "$REFLECTOR_MIRROR_COUNT" --protocol https \
        --sort rate --save /etc/pacman.d/mirrorlist; then
        emit_fail 'reflector no pudo escribir /etc/pacman.d/mirrorlist.'
        return 1
    fi
    if ! pacman -Syy; then
        emit_fail 'No se pudo refrescar la base de datos tras actualizar mirrors.'
        return 1
    fi

    emit_pass 'Lista de mirrors actualizada'
    return 0
}

# ╒══════════════════════════════════════════════════════════╕
# │                    SERVICIOS Y SESIÓN                    │
# ╘══════════════════════════════════════════════════════════╛
# Se ejecutan al final, nunca justo después de instalar el paquete: habilitar
# la red a mitad de la instalación puede cortar la conexión, y los servicios
# de usuario necesitan sesión y XDG_RUNTIME_DIR, que no existe bajo sudo.
session_systemctl_user() {
    local user_id
    user_id=$(id -u "$real_user")
    sudo -u "$real_user" \
        XDG_RUNTIME_DIR="/run/user/${user_id}" \
        systemctl --user "$@" 2> /dev/null
}

session_enable_now_user() {
    session_systemctl_user enable "$@"
    session_systemctl_user start "$@"
}

service_unit_exists() {
    local unit_name="$1"
    [[ -n "$(systemctl list-unit-files --no-legend -- "$unit_name" 2> /dev/null)" ]]
}

service_unit_exists_user() {
    local unit_name="$1"
    [[ -n "$(session_systemctl_user list-unit-files --no-legend -- "$unit_name")" ]]
}

service_enable_system() {
    local unit_name
    emit_step "Habilitar servicios de sistema (${#SYSTEM_SERVICES[@]} unidades)"
    for unit_name in "${SYSTEM_SERVICES[@]}"; do
        if ! service_unit_exists "$unit_name"; then
            emit_item_info "${unit_name}: unidad no disponible, se omite"
            continue
        fi
        if ((dry_run)); then
            emit_item_info "simulación: systemctl enable --now ${unit_name}"
            continue
        fi
        if systemctl enable --now "$unit_name"; then
            emit_item_pass "${unit_name} habilitado"
        else
            emit_item_fail "${unit_name}: no se pudo habilitar"
        fi
    done
    return 0
}

service_enable_user() {
    local unit_name
    emit_step "Habilitar servicios de usuario (${#USER_SERVICES[@]} unidades)"
    for unit_name in "${USER_SERVICES[@]}"; do
        if ! service_unit_exists_user "$unit_name"; then
            emit_item_info "${unit_name}: unidad de usuario no disponible, se omite"
            continue
        fi
        if ((dry_run)); then
            emit_item_info "simulación: systemctl --user enable --now ${unit_name}"
            continue
        fi
        if session_enable_now_user "$unit_name"; then
            emit_item_pass "${unit_name} (usuario) habilitado"
        else
            emit_item_fail "${unit_name}: no se pudo habilitar"
        fi
    done
    return 0
}

# Unidades propias del repositorio, no de paquete ni de dotdrop: se enlazan
# desde el home del usuario a ~/.config/systemd/user/ y se activa linger para
# que el manager de usuario corra sin sesión. Como OnBootSec ya venció, la
# primera ejecución de cada timer ocurre al habilitarlo.
service_link_kasumi_units() {
    local user_home source_dir target_dir unit_file
    user_home=$(priv_user_home "$real_user")
    source_dir="${user_home}/.kasumi/dotfiles/config/systemd/user"
    target_dir="${user_home}/.config/systemd/user"

    for unit_file in "${KASUMI_USER_UNITS[@]}"; do
        if ((dry_run)); then
            emit_item_info "simulación: ln -sf ${source_dir}/${unit_file} ${target_dir}/${unit_file}"
            continue
        fi
        sudo -u "$real_user" mkdir -p "$target_dir"
        sudo -u "$real_user" ln -sf "${source_dir}/${unit_file}" "${target_dir}/${unit_file}"
    done

    if ((dry_run)); then
        emit_item_info "simulación: systemctl --user daemon-reload y habilitar ${KASUMI_TIMERS[*]}"
        return 0
    fi

    if ! session_systemctl_user daemon-reload; then
        emit_warn 'No se pudo recargar el systemd de usuario.'
    fi
    if ! loginctl enable-linger "$real_user"; then
        emit_warn "No se pudo habilitar linger para ${real_user}."
    fi
    for unit_file in "${KASUMI_TIMERS[@]}"; do
        if session_enable_now_user "$unit_file"; then
            emit_item_pass "${unit_file} (usuario) habilitado"
        else
            emit_item_fail "${unit_file}: no se pudo habilitar"
        fi
    done
    return 0
}

service_enable_all() {
    service_enable_system
    service_enable_user
    service_link_kasumi_units
    return 0
}

session_add_group() {
    local group_name="$1"
    if ! getent group "$group_name" > /dev/null 2>&1; then
        emit_skip "Grupo ${group_name} no existe; se omite"
        return 0
    fi
    if usermod -aG "$group_name" "$real_user"; then
        emit_pass "Usuario ${real_user} agregado al grupo ${group_name}"
    else
        emit_warn "No se pudo agregar ${real_user} al grupo ${group_name}."
    fi
    return 0
}

session_ensure_group() {
    local group_name="$1"
    if getent group "$group_name" > /dev/null 2>&1; then
        return 0
    fi
    if groupadd -f "$group_name"; then
        return 0
    fi
    emit_warn "No se pudo crear el grupo ${group_name}."
    return 0
}

# zsh como shell por defecto y grupos requeridos por waybar (input para
# teclado y ratón, fuse para montajes de usuario).
session_apply_post() {
    local zsh_path current_shell
    if pkg_is_installed zsh; then
        zsh_path=$(command -v zsh)
        current_shell=$(priv_user_shell "$real_user")
        if [[ $current_shell == "$zsh_path" ]]; then
            emit_skip 'Shell por defecto ya es zsh'
        elif ((dry_run)); then
            emit_info "Simulación activa: no se cambia la shell a ${zsh_path}"
        elif sudo -u "$real_user" chsh -s "$zsh_path"; then
            emit_pass 'Shell por defecto cambiada a zsh'
        else
            emit_warn 'No se pudo cambiar la shell por defecto.'
        fi
    else
        emit_warn 'zsh no está instalado; se omite el cambio de shell.'
    fi

    if ((dry_run)); then
        emit_info "Simulación activa: no se agrega ${real_user} a los grupos input y fuse"
        emit_info 'Reinicia la sesión para aplicar shell y grupos'
        return 0
    fi

    session_add_group input
    session_ensure_group fuse
    session_add_group fuse
    emit_info 'Reinicia la sesión para aplicar shell y grupos'
    return 0
}

# ╒══════════════════════════════════════════════════════════╕
# │                         PERFILES                         │
# ╘══════════════════════════════════════════════════════════╛
profile_all_names() { group_names; }

profile_desktop_run() {
    system_prepare || return 1
    system_update_mirrors
    if pkg_needs_paru; then
        pkg_require_paru || true # benigno: solo avisa y el grupo fallará al instalar AUR
    fi
    group_install_batch "${PROFILE_DESKTOP[@]}" || return 1
    emit_pass 'Escritorio Wayland listo'
    service_enable_all
    session_apply_post
    return 0
}

profile_all_run() {
    local -a all_groups=()
    system_prepare || return 1
    system_update_mirrors
    if pkg_needs_paru; then
        pkg_require_paru || true # benigno: solo avisa y el grupo fallará al instalar AUR
    fi
    mapfile -t all_groups < <(profile_all_names)
    group_install_batch "${all_groups[@]}" || return 1
    emit_pass 'Instalación completa'
    service_enable_all
    session_apply_post
    return 0
}

# ╒══════════════════════════════════════════════════════════╕
# │                           MENÚ                           │
# ╘══════════════════════════════════════════════════════════╛
ui_menu_show() {
    printf '\n'
    emit_step 'Instalador de paquetes (pacman + paru)'
    printf '  %s1)%s Preparar sistema (sincronizar bases y mirrors)\n' "$C_YEL" "$C_RST"
    printf '  %s2)%s Escritorio Wayland (mínimo usable)\n' "$C_YEL" "$C_RST"
    printf '  %s3)%s Instalación completa (todos los grupos)\n' "$C_YEL" "$C_RST"
    printf '  %s4)%s Instalar grupo(s) concretos\n' "$C_YEL" "$C_RST"
    printf '  %s5)%s Auditoría (nombres y dependencias)\n' "$C_YEL" "$C_RST"
    printf '  %s6)%s Servicios y sesión (post-instalación)\n' "$C_YEL" "$C_RST"
    printf '  %s0)%s Salir\n' "$C_YEL" "$C_RST"
    printf '\n'
}

ui_menu_run() {
    local option
    local -a all_groups=()
    while true; do
        ui_menu_show
        printf '   > Seleccione una opción: '
        if ! IFS= read -r option; then
            printf '\n'
            break
        fi
        case "$option" in
            1)
                if ui_confirm; then
                    system_prepare || continue
                    system_update_mirrors
                fi
                ;;
            2) profile_desktop_run || true ;;
            3) profile_all_run || true ;;
            4) group_select || true ;;
            5)
                audit_names || true # benigno: el resumen de dependencias sigue igual
                mapfile -t all_groups < <(group_names)
                audit_dependencies "${all_groups[@]}"
                ;;
            6)
                service_enable_all
                session_apply_post
                ;;
            0)
                emit_info 'Saliendo'
                break
                ;;
            *)
                emit_warn "Opción inválida: ${option}."
                sleep "$MENU_INVALID_DELAY_SECONDS"
                ;;
        esac
        printf '\n   > Presione Enter para volver al menú: '
        if ! IFS= read -r _; then
            printf '\n'
            break
        fi
    done
    return 0
}

# ╒══════════════════════════════════════════════════════════╕
# │                     PUNTO DE ENTRADA                     │
# ╘══════════════════════════════════════════════════════════╛
main() {
    local action=''
    local -a action_arguments=() all_groups=()

    if [[ ${1:-} == -h || ${1:-} == --help ]]; then
        ui_usage
        return 0
    fi

    priv_require_root "$@" || return 1
    real_user="${SUDO_USER:-$(id -un)}"
    work_dir=$(mktemp -d "${TMPDIR:-/tmp}/${SCRIPT_NAME}.XXXXXX")
    priv_keepalive_start
    trap cleanup EXIT

    while (($# > 0)); do
        case "$1" in
            --dry-run)
                dry_run=1
                shift
                ;;
            --list)
                action=list
                shift
                ;;
            --check)
                action=check
                shift
                ;;
            --deps)
                action=deps
                shift
                action_arguments=("$@")
                set --
                ;;
            --install)
                action=install
                shift
                action_arguments=("$@")
                set --
                ;;
            --all)
                action=all
                shift
                ;;
            --services)
                action=services
                shift
                ;;
            -h | --help)
                ui_usage
                return 0
                ;;
            --)
                shift
                break
                ;;
            -?*)
                emit_fail "opción desconocida: ${1}."
                ui_usage >&2
                return 2
                ;;
            *)
                emit_fail "argumento desconocido: ${1}."
                ui_usage >&2
                return 2
                ;;
        esac
    done

    case "$action" in
        list)
            group_show
            return 0
            ;;
        check)
            audit_names
            return $?
            ;;
        deps)
            if ((${#action_arguments[@]} > 0)); then
                audit_dependencies "${action_arguments[@]}"
            else
                mapfile -t all_groups < <(group_names)
                audit_dependencies "${all_groups[@]}"
            fi
            return $?
            ;;
        install)
            if ((${#action_arguments[@]} == 0)); then
                emit_fail 'falta el nombre del grupo.'
                ui_usage >&2
                return 2
            fi
            group_install_batch "${action_arguments[@]}"
            return $?
            ;;
        all)
            profile_all_run
            return $?
            ;;
        services)
            service_enable_all
            session_apply_post
            return 0
            ;;
        '')
            ui_menu_run
            ;;
        *)
            emit_fail "acción desconocida: ${action}."
            ui_usage >&2
            return 2
            ;;
    esac
}

main "$@"
