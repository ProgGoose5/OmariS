#!/usr/bin/env bash
# ============================================================
#  jwm-setup.sh — Configura JWM una sola vez
#  Uso:  bash ~/.config/jwm-setup.sh
# ============================================================
set -euo pipefail

# ---------- Funciones de log ----------
info()  { printf '\e[32m[INFO]\e[0m  %s\n' "$*"; }
aviso() { printf '\e[33m[AVISO]\e[0m %s\n' "$*"; }
error() { printf '\e[31m[ERROR]\e[0m %s\n' "$*" >&2; }

# ---------- Rutas ----------
JWM_DIR="$HOME/.jwm"
JWM_MENU="$JWM_DIR/menu"
JWM_RC="$HOME/.jwmrc"
WALLPAPER="/usr/share/antiX/wallpaper/antiX-wallpaper.png"

# ---------- 1. Asegurar directorio ~/.jwm ----------
if [[ ! -d "$JWM_DIR" ]]; then
  info "Creando $JWM_DIR ..."
  mkdir -p "$JWM_DIR"
fi

# ---------- 2. Comprobar ~/.jwm/menu (para el Include) ----------
if [[ ! -f "$JWM_MENU" ]]; then
  aviso "No existe $JWM_MENU."
  aviso "El menú de JWM solo mostrará las entradas manuales del .jwmrc."
  if [[ -d /etc/skel/.jwm ]]; then
    aviso "Copiando plantilla desde /etc/skel/.jwm ..."
    cp -r /etc/skel/.jwm/. "$JWM_DIR/" 2>/dev/null || true
    info "Plantilla copiada (si existía)."
  else
    aviso "No hay plantilla en /etc/skel/.jwm. Crea $JWM_MENU manualmente."
  fi
else
  info "Ya existe $JWM_MENU. OK."
fi

# ---------- 3. Fondo de pantalla ----------
if [[ -f "$WALLPAPER" ]]; then
  info "Fondo encontrado: $WALLPAPER"
else
  aviso "No se encontró $WALLPAPER."
  if command -v xsetroot >/dev/null 2>&1; then
    info "Aplicando color sólido #202020 con xsetroot ..."
    xsetroot -solid "#202020" || aviso "xsetroot falló (¿hay servidor X?)."
  else
    aviso "xsetroot no está instalado. Instala x11-xserver-utils si quieres fallback."
  fi

  # Parchear el .jwmrc si contiene la línea de feh
  if [[ -f "$JWM_RC" ]] && grep -q 'feh --bg-scale' "$JWM_RC" 2>/dev/null; then
    info "Parcheando $JWM_RC: feh → xsetroot ..."
    sed -i 's|feh --bg-scale .*|xsetroot -solid "#202020"|' "$JWM_RC"
  fi
fi

# ---------- 4. Validar la configuración de JWM ----------
if command -v jwm >/dev/null 2>&1; then
  info "Validando $JWM_RC con 'jwm -p' ..."
  if jwm -p -f "$JWM_RC" 2>/tmp/jwm-check.err; then
    info "La configuración de JWM es válida."
  else
    aviso "JWM reportó posibles problemas (no siempre fatales):"
    cat /tmp/jwm-check.err
  fi
else
  aviso "jwm no está en PATH; no se puede validar."
fi

# ---------- 5. Reiniciar JWM si está corriendo ----------
if pgrep -x jwm >/dev/null 2>&1; then
  info "JWM está corriendo. Reiniciándolo para aplicar cambios ..."
  jwm -restart 2>/dev/null || aviso "No se pudo reiniciar JWM automáticamente."
else
  info "JWM no está corriendo. Arráncalo cuando quieras con: jwm &"
fi

info "Listo. Configuración aplicada."

