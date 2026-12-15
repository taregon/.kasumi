#!/usr/bin/env bash
# https://blog.programster.org/btrfs-cheatsheet
# Este script configura y ejecuta mantenimiento para Btrfs:
#
# 1. CONFIGURACIÓN:
#    - Crea o reemplaza /etc/default/btrfsmaintenance con valores optimizados
#      para un sistema con particiones Btrfs separadas en NVMe DRAM-less.
#    - Los timers generados (btrfs-scrub.timer, btrfs-balance.timer, btrfs-trim.timer)
#      son no-templados (sin @) y aplican globalmente a los mountpoints listados.
#    - El alcance y comportamiento se definen 100% en /etc/default/btrfsmaintenance.
#
# 2. MANTENIMIENTO PROGRAMADO:
#    - Scrub mensual en root y /home (chequeo de integridad con reparación automática).
#    - Balance mensual suave (umbrales 65-85 para reclaim de chunks sin sobrecarga IO).
#    - TRIM semanal en root y /home (crucial para rendimiento y longevidad del NVMe).
#    - Defrag desactivado (no recomendado en SSD).
#
# 3. MANTENIMIENTO INMEDIATO:
#    - Limpia caché de pacman (mantiene 2 versiones).
#    - Limpia journal antiguo (8 semanas, max 200MB).
#    - Elimina paquetes huérfanos.
#    - Ejecuta balance manual si el uso supera el 80%.
#
# Después de actualizar la configuración, refresca con:
#   /usr/share/btrfsmaintenance/btrfsmaintenance-refresh-cron.sh
#   btrfs device stats /
#   btrfs device stats /home
set -euo pipefail

# ── Colores ────────────────────────────────────────────────
C_STEP="\033[0;34m"   # blue
C_OK="\033[0;32m"     # green
C_ACTION="\033[0;33m" # yellow
C_RST="\033[0m"       # reset

CONFIG_FILE="/etc/default/btrfsmaintenance"
BACKUP_FILE="${CONFIG_FILE}-$(date +%Y%m%d-%H%M%S).bak"
THRESHOLD=80
BTRFS_MOUNTPOINTS=("/" "/home")

TEMP_DIR=$(mktemp -d) || {
    echo "  Error creando directorio temporal"
    exit 1
}
TEMP_CONFIG_FILE="$TEMP_DIR/btrfsmaintenance.tmp"

trap 'rm -rf "$TEMP_DIR"' EXIT

# ────────────────────────────────────────────────────────────
echo -e "${C_STEP}OPTIMIZACIÓN Y MANTENIMIENTO PROACTIVO DE BTRFS${C_RST}"
echo -e "${C_STEP}Evita bloqueos por falta de espacio${C_RST}"
echo -e "${C_STEP}para nuevos chunks de metadata${C_RST}"

# ── Privilegios ────────────────────────────────────────────
if [[ $EUID -ne 0 ]]; then
    echo
    echo "  Este script debe ejecutarse como root."
    echo "Ejemplo: sudo $0"
    exit 1
fi

# ── Dependencia ────────────────────────────────────────────
echo
echo "  Revisando si btrfsmaintenance está instalado"

if ! pacman -Q btrfsmaintenance &> /dev/null; then
    echo "     No está instalado. Instalando..."
    pacman -S --needed --noconfirm btrfsmaintenance
else
    echo "     Ya está instalado."
fi

# ─[ AJUSTES BTRFSMAINTENANCE ]───────────────────────────────
cat << EOF > "$TEMP_CONFIG_FILE"
# Configuración recomendada para root Btrfs en NVMe DRAM-less

BTRFS_LOG_OUTPUT="journal"

# ────────────────────────────────────────────────────────────
# Balance: mensual, umbrales conservadores
BTRFS_BALANCE_MOUNTPOINTS="/ /home"
BTRFS_BALANCE_PERIOD="monthly"
BTRFS_BALANCE_DUSAGE="65 85"
BTRFS_BALANCE_MUSAGE="65"

# ────────────────────────────────────────────────────────────
# Scrub: mensual, prioridad baja
BTRFS_SCRUB_MOUNTPOINTS="/ /home"
BTRFS_SCRUB_PERIOD="monthly"
BTRFS_SCRUB_PRIORITY="idle"
BTRFS_SCRUB_READ_ONLY="false"

# ────────────────────────────────────────────────────────────
# TRIM: semanal (clave en SSD/NVMe sin DRAM)
BTRFS_TRIM_MOUNTPOINTS="/ /home"
BTRFS_TRIM_PERIOD="weekly"
BTRFS_TRIM_ARGS="--verbose"

# ────────────────────────────────────────────────────────────
# Defrag: desactivado
BTRFS_DEFRAG_PERIOD="none"

# ────────────────────────────────────────────────────────────
# Evita concurrencia para no saturar I/O
BTRFS_ALLOW_CONCURRENCY="false"
EOF

# ── BACKUP PREVIO ───────────────────────────────────────────
if [[ ! -f "$CONFIG_FILE" ]]; then
    echo
    echo -e "${C_ACTION}  Creando archivo de configuración ${C_RST}"
    mv "$TEMP_CONFIG_FILE" "$CONFIG_FILE" || {
        echo "Error moviendo temporal"
        exit 1
    }
elif cmp -s "$CONFIG_FILE" "$TEMP_CONFIG_FILE"; then
    echo
    echo "  Sin ajustes nuevos"
    rm "$TEMP_CONFIG_FILE"
else
    echo
    echo -e "${C_ACTION}  Cambios detectados.${C_RST} Creando respaldo..."
    cp "$CONFIG_FILE" "$BACKUP_FILE"
    mv "$TEMP_CONFIG_FILE" "$CONFIG_FILE"
fi

# ── REFRESH ────────────────────────────────────────────────
echo
echo -e "${C_ACTION}  Refrescando configuración de btrfsmaintenance…${C_RST}"

if [ -x /usr/share/btrfsmaintenance/btrfsmaintenance-refresh-cron.sh ]; then
    /usr/share/btrfsmaintenance/btrfsmaintenance-refresh-cron.sh 2> /dev/null
else
    echo "Nota: esta versión no incluye refresh de cron."
fi

# ── TIMERS ─────────────────────────────────────────────────
echo
echo "  Verificando timers de mantenimiento:"

for timer in \
    btrfs-scrub.timer \
    btrfs-trim.timer \
    btrfs-balance.timer; do
    # Ojo: list-unit-files imprime "nombre estado preset", así que el
    # nombre debe anclarse con un espacio final; `grep -qx` nunca
    # coincidía y este bloque se saltaba siempre.
    if grep -q "^${timer//./\.} " < <(systemctl list-unit-files --type=timer --all); then
        if systemctl is-enabled --quiet "$timer"; then
            if systemctl is-active --quiet "$timer"; then
                echo -e "   ${C_OK} ${C_RST} $timer activo"
            else
                echo -e "   ${C_ACTION} ${C_RST} $timer habilitado, iniciando…"
                systemctl start "$timer"
            fi
        else
            echo -e "   ${C_ACTION} ${C_RST} $timer habilitando y arrancando…"
            systemctl enable --now "$timer"
        fi
    else
        echo -e "   ${C_ACTION} ${C_RST} $timer no existe en este sistema"
    fi
done

echo
echo -e "${C_ACTION}  Próxima ejecución de mantenimiento Btrfs:${C_RST}"
systemctl list-timers | grep btrfs || true

# ─[ PURGAR CACHE ]───────────────────────────────────────────
# Limpiar con paccache los paquetes que se almacenan en /var/cache/pacman/pkg/
#  r: Borra versiones antiguas de paquetes instalados
#  u: Borra paquetes que ya no están instalados
#  k: Mantiene solo las últimas N versiones de cada paquete instalado
echo
echo "  Limpiando caché pacman (manteniendo 2 versiones)"

CACHE_HUMAN() { du -sh /var/cache/pacman/pkg/ | awk '{print $1}'; }
CACHE_BYTES() { du -sb /var/cache/pacman/pkg/ | awk '{print $1}'; }

CACHE_SIZE_OLD=$(CACHE_HUMAN)
CACHE_BYTES_OLD=$(CACHE_BYTES)

paccache -ruk2

CACHE_SIZE_NEW=$(CACHE_HUMAN)
CACHE_BYTES_NEW=$(CACHE_BYTES)

if [ "$CACHE_BYTES_OLD" -ne "$CACHE_BYTES_NEW" ]; then
    SAVED=$((CACHE_BYTES_OLD - CACHE_BYTES_NEW))
    SAVED_SIZE=$(numfmt --to=iec $SAVED)
    echo "     Caché reducida: $CACHE_SIZE_OLD -> $CACHE_SIZE_NEW (-$SAVED_SIZE)"
else
    echo "     Caché sin cambios: $CACHE_SIZE_NEW"
fi

# ─[ LIMPIAR LOGS DEL SISTEMA ]───────────────────────────────
#  --vacuum-time=8weeks: Borra todos los logs más antiguos de 8 semanas (protege los recientes).
#  --vacuum-size=200M: Limita el tamaño total del journal a un máximo de ~200 MiB.
# Combinado: Si después de aplicar el tiempo aún excede 200 MiB,
# borra logs más antiguos dentro de las 8 semanas.
echo
echo "  Limpiando journal antiguo"
journalctl --vacuum-time=8weeks --vacuum-size=200M

# ─[ ELIMINAR HUÉRFANOS ]─────────────────────────────────────
# Elimina paquetes huérfanos (instalados como dependencias y ya no requeridos).
echo
echo "  Eliminando paquetes huérfanos"

mapfile -t orphans < <(pacman -Qtdq)

if [ ${#orphans[@]} -gt 0 ]; then
    for pkg in "${orphans[@]}"; do
        pacman -Rns --noconfirm "$pkg"
    done
else

    echo "     No hay paquetes huérfanos."
fi

# ── REDISTRIBUCIÓN DE BLOQUES DE DATOS Y METADATOS ──────────
# Btrfs divide el almacenamiento en chunks de metadatos y datos.
# Con el tiempo, algunos chunks se llenan más que otros.
# El balance permite mover datos de chunks parcialmente llenos
# a otros chunks más libres, compactando el uso y liberando espacio
# para mantener el rendimiento y prevenir errores de espacio.

declare -A PROCESSED_UUIDS
echo
echo -e "${C_ACTION}  REDISTRIBUCIÓN DE BLOQUES DE DATOS Y METADATOS${C_RST}"

while read -r MOUNTPOINT BTRFS_UUID; do
    [[ -z "$BTRFS_UUID" ]] && continue

    [[ " ${BTRFS_MOUNTPOINTS[*]} " =~ ${MOUNTPOINT} ]] || continue

    [[ -n "${PROCESSED_UUIDS[$BTRFS_UUID]+x}" ]] && continue
    PROCESSED_UUIDS[$BTRFS_UUID]=1

    echo
    echo -e "${C_STEP}BALANCE DE BTRFS:${C_RST} $BTRFS_UUID (UUID)"
    echo -e "${C_ACTION}Mountpoint : $MOUNTPOINT${C_RST}"
    echo "    Estado :"

    printf '%b' "$C_STEP"
    df -h "$MOUNTPOINT"
    printf '%b' "$C_RST"

    btrfs filesystem usage "$MOUNTPOINT" | grep -E \
        "Device allocated|Unallocated|Free \(statfs|Data.*Used|Metadata.*Used"

    USAGE_PERCENT=$(df "$MOUNTPOINT" | awk 'NR==2 {print $5}' | tr -d '%')

    echo
    if ((USAGE_PERCENT > THRESHOLD)); then
        echo -e "${C_ACTION}  Uso alto (${USAGE_PERCENT}%).${C_RST} Ejecutando balance suave…"
        btrfs balance start -musage=65 -dusage=65 "$MOUNTPOINT"
        echo "  Balance finalizado."
    else
        echo -e "${C_OK}  Uso bajo (${USAGE_PERCENT}%).${C_RST} No se ejecuta balance."
    fi
done < <(findmnt -rn -t btrfs -o TARGET,UUID | sort -u)

echo
echo "  Listo!"
