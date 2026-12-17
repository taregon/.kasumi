#!/usr/bin/env bash
# 20-install-paru.sh: instala paru desde AUR en un directorio temporal aislado.
# Alcance: dependencias base (pacman), clon AUR y makepkg -si. Perfil: desktop.

# ── Guarda de intérprete (INT-09) ──
if [ -z "${BASH_VERSION:-}" ]; then
    printf '>>FAIL %s requiere bash; invocado con otro intérprete.\n' "$0" >&2
    # shellcheck disable=SC2317
    return 1 2> /dev/null || exit 1
fi
if ((BASH_VERSINFO[0] * 100 + BASH_VERSINFO[1] < 502)); then
    printf '>>FAIL %s requiere bash >= 5.2; en uso %s.\n' \
        "${0##*/}" "$BASH_VERSION" >&2
    # shellcheck disable=SC2317
    return 1 2> /dev/null || exit 1
fi

set -euo pipefail

# ── Constantes ──
SCRIPT_NAME="${0##*/}"
readonly SCRIPT_NAME

readonly -a REQUIRED_COMMANDS=(git makepkg pacman sudo)

# ── Colores ──
if [ -t 1 ]; then
    readonly C_BLU=$'\033[0;34m' C_GRN=$'\033[0;32m' \
        C_RED=$'\033[0;31m' C_RST=$'\033[0m'
else
    readonly C_BLU='' C_GRN='' C_RED='' C_RST=''
fi

# ── Helpers ──
usage() {
    printf '%s>>HELP Uso: %s [-h]%s\n' "$C_BLU" "$SCRIPT_NAME" "$C_RST"
    printf '  :: Opciones\n'
    printf '      -h, --help  Muestra esta ayuda\n'
}

check_requirements() {
    local command_name
    local -a missing=()
    for command_name in "${REQUIRED_COMMANDS[@]}"; do
        command -v "$command_name" > /dev/null || missing+=("$command_name")
    done
    ((${#missing[@]} == 0)) && return 0
    printf '%s>>FAIL faltan comandos: %s%s\n' \
        "$C_RED" "${missing[*]}" "$C_RST" >&2
    return 1
}

cleanup() {
    if [[ -n ${tmp_dir:-} && -d ${tmp_dir} ]]; then
        rm -rf -- "$tmp_dir"
    fi
    return 0
}

# ── Entrada ──
main() {
    while (($# > 0)); do
        case "$1" in
            -h | --help)
                usage
                return 0
                ;;
            --)
                shift
                break
                ;;
            -*)
                printf '%s>>FAIL argumento desconocido: %s%s\n' \
                    "$C_RED" "$1" "$C_RST" >&2
                usage >&2
                return 2
                ;;
            *)
                printf '%s>>FAIL argumento inesperado: %s%s\n' \
                    "$C_RED" "$1" "$C_RST" >&2
                usage >&2
                return 2
                ;;
        esac
    done

    if ((EUID == 0)); then
        printf '%s>>FAIL no ejecutar como root; makepkg rechaza privilegios elevados.%s\n' \
            "$C_RED" "$C_RST" >&2
        printf '   Ejecutar como usuario normal; el script usa sudo para pacman.\n' >&2
        return 1
    fi

    check_requirements || return 1

    if command -v paru > /dev/null 2>&1; then
        printf '%s>>SKIP ya existe: paru%s\n' "$C_BLU" "$C_RST"
        return 0
    fi

    printf '%s>>STEP [1/2] Instalar dependencias base...%s\n' \
        "$C_BLU" "$C_RST"
    if ! sudo pacman -S --needed --noconfirm base-devel git; then
        printf '%s>>FAIL no se pudieron instalar las dependencias base.%s\n' \
            "$C_RED" "$C_RST" >&2
        return 1
    fi

    printf '%s>>STEP [2/2] Compilar e instalar paru desde AUR...%s\n' \
        "$C_BLU" "$C_RST"
    # Global a propósito: el trap EXIT corre después de que main retorna.
    tmp_dir="$(mktemp -d "${TMPDIR:-/tmp}/${SCRIPT_NAME}.XXXXXX")"
    trap cleanup EXIT

    if ! git clone https://aur.archlinux.org/paru.git "$tmp_dir/paru"; then
        printf '%s>>FAIL no se pudo clonar el repositorio de paru.%s\n' \
            "$C_RED" "$C_RST" >&2
        return 1
    fi

    if ! (cd -- "$tmp_dir/paru" && makepkg -si --noconfirm); then
        printf '%s>>FAIL falló la compilación o instalación de paru.%s\n' \
            "$C_RED" "$C_RST" >&2
        return 1
    fi

    printf '%s>>PASS instalado: paru%s\n' "$C_GRN" "$C_RST"
}

main "$@"
