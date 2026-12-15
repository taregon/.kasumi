#!/usr/bin/env bash

# Cámara virtual V4L2 para compartir pantalla en Wayland (Sway/Hyprland).
#
# Instala dependencias, configura persistencia en modules-load.d y
# modprobe.d (device=/dev/video8, label="Wayland Screen Share"), y
# recarga el módulo v4l2loopback.
#

set -euo pipefail

virtual_camera_number=8
virtual_camera_name="Wayland Screen Share"

# ── Colores ────────────────────────────────────────────────
C_STEP="\033[0;34m"   # blue
C_OK="\033[0;32m"     # green
C_ACTION="\033[0;33m" # yellow
C_RST="\033[0m"       # reset

echo -e "\n${C_STEP}  Instalando dependencias...${C_RST}\n"

# Los cinco paquetes están en los repos oficiales (extra), así que
# pacman basta: no se necesita paru.
# v4l2loopback-dkms sólo declara `dkms` como dependencia. Los headers
# del kernel en ejecución hay que asegurarlos aquí, porque sin ellos
# DKMS no compila el módulo y el fallo aparece después como
# "/dev/video8 no existe", que despista sobre la causa real.
case "$(uname -r)" in
    *-lts) headers_pkg="linux-lts-headers" ;;
    *-zen) headers_pkg="linux-zen-headers" ;;
    *-hardened) headers_pkg="linux-hardened-headers" ;;
    *) headers_pkg="linux-headers" ;;
esac

sudo pacman -S --needed --noconfirm \
    "$headers_pkg" \
    wf-recorder \
    v4l2loopback-dkms \
    v4l2loopback-utils \
    v4l-utils

# ── Carga automática del módulo ─────────────────────────────

echo -e "\n${C_STEP}  Configurando persistencia del módulo...${C_RST}\n"

echo -e "   ${C_ACTION}  /etc/modules-load.d/v4l2loopback.conf${C_RST}"

sudo tee /etc/modules-load.d/v4l2loopback.conf > /dev/null << EOF
v4l2loopback
EOF

echo -e "   ${C_ACTION}  /etc/modprobe.d/v4l2loopback.conf${C_RST}"

sudo tee /etc/modprobe.d/v4l2loopback.conf > /dev/null << EOF
options v4l2loopback \
  devices=1 \
  video_nr=${virtual_camera_number} \
  card_label="${virtual_camera_name}" \
  exclusive_caps=1
EOF

echo -e "\n${C_STEP}  Reiniciando módulo v4l2loopback...${C_RST}\n"

# DKMS compila contra el kernel en ejecución: se confirma que el
# módulo existe antes de tocar nada, para no confundir "no cargó" con
# "no se compiló".
if ! grep -q "^v4l2loopback/.*$(uname -r)" < <(dkms status 2> /dev/null); then
    echo -e "   ${C_ACTION}  DKMS no reporta v4l2loopback para $(uname -r)${C_RST}"
    echo "     Revisa: dkms status | journalctl -k"
    exit 1
fi

sudo modprobe -r v4l2loopback 2> /dev/null || true # módulo podría no estar cargado aún
if ! sudo modprobe v4l2loopback; then
    echo -e "   ${C_ACTION}  modprobe v4l2loopback falló${C_RST}"
    echo "     Revisa: dmesg | tail   /   v4l2-ctl --list-devices"
    exit 1
fi

sleep 1
if [[ ! -e /dev/video${virtual_camera_number} ]]; then
    echo -e "   ${C_ACTION}  No se detectó /dev/video${virtual_camera_number}${C_RST}"
    echo "     Revisa dmesg para más detalles."
    exit 1
fi

v4l2-ctl --list-devices

echo -e "\n${C_OK}  Configuración completada.${C_RST}\n"
echo -e "Dispositivo esperado:\n  /dev/video${virtual_camera_number}\n"
echo -e "Siguiente paso:\n  ejecutar el script de captura de pantalla\n"
echo -e "Ejemplo:\n  sharescreen /dev/video${virtual_camera_number}\n"
