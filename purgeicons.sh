```
***#!/usr/bin/env bash**

***# ============================================================**

***#  purgeicons — Recorta y purga iconos para sistema cerrado**

***#**

***#  Crea un tema "papirus-mini" con SOLO los iconos usados por**

***#  ~/.jwmrc (y opcionalmente los que piden las apps vía strace),**

***#  y apunta JWM + GTK a él.**

***#**

***#  Uso:**

***#    purgeicons                        # recorta según .jwmrc**

***#    purgeicons --dry-run              # solo audita, no toca nada**

***#    purgeicons --with-app-icons pcmanfm falkon**

***#                                       # añade iconos que piden esas apps**

***#    purgeicons --list-apps pcmanfm    # muestra qué iconos pide una app**

***#    purgeicons --restore              # restaura el último backup**

***#    purgeicons --help**

***#**

***#  Idempotente. No borra nada del sistema: solo escribe en**

***#  ~/.local/share/icons/papirus-mini y en los configs de usuario.**

***# ============================================================**

***set -euo pipefail**


***# ---------- Configuración ----------**

***JWM_RC="${JWM_RC:-$HOME/.jwmrc}"**

***SRC_THEME="${SRC_THEME:-/usr/share/icons/papirus-antix}"**

***DEST_NAME="papirus-mini"**

***DEST_THEME="$HOME/.local/share/icons/$DEST_NAME"**

***BACKUP_DIR="$HOME/.local/share/icons/.${DEST_NAME}-backups"**

***GTK3_CONF="$HOME/.config/gtk-3.0/settings.ini"**

***GTK2_CONF="$HOME/.gtkrc-2.0"**


***DRY_RUN=0**

***RESTORE=0**

***LIST_APPS=0**

***declare -a APP_ICONS=()**

***declare -a APPS_TO_TRACE=()**


***# ---------- Parseo de argumentos ----------**

***while [[ $# -gt 0 ]]; do**

  ***case "$1" in**

    ***--dry-run)       DRY_RUN=1; shift ;;**

    ***--restore)       RESTORE=1; shift ;;**

    ***--list-apps)     LIST_APPS=1; shift ;;**

    ***--with-app-icons)**

      ***shift**

      ***while [[ $# -gt 0 && "$1" != --* ]]; do**

        ***APPS_TO_TRACE+=("$1"); shift**

      ***done**

      ***;;**

    ***-h|--help)**

      ***sed -n '2,20p' "$0"; exit 0 ;;**

    ****) echo "Opción desconocida: $1" >&2; exit 1 ;;**

  ***esac**

***done**


***# ---------- Log ----------**

***info()  { printf '\e[32m[INFO]\e[0m  %s\n' "$*"; }**

***aviso() { printf '\e[33m[AVISO]\e[0m %s\n' "$*"; }**

***error() { printf '\e[31m[ERROR]\e[0m %s\n' "$*" >&2; }**

***die()   { error "$*"; exit 1; }**


***# ---------- Comprobaciones ----------**

***[[ -f "$JWM_RC" ]] || die "No existe $JWM_RC"**

***[[ -d "$SRC_THEME" ]] || die "No existe el tema origen: $SRC_THEME"**

***command -v jwm >/dev/null 2>&1 || aviso "jwm no está en PATH (seguimos igual)."**


***# ============================================================**

***#  Modo --list-apps**

***# ============================================================**

***if [[ "$LIST_APPS" -eq 1 ]]; then**

  ***[[ "${#APPS_TO_TRACE[@]}" -gt 0 ]] || die "Uso: purgeicons --list-apps <app> [app2 ...]"**

  ***command -v strace >/dev/null 2>&1 || die "strace no está instalado (apt install strace)"**

  ***for app in "${APPS_TO_TRACE[@]}"; do**

    ***command -v "$app" >/dev/null 2>&1 || { aviso "No encuentro '$app' en PATH, salto."; continue; }**

    ***log="/tmp/purgeicons-$app.log"**

    ***info "Trazando '$app' durante 5s ..."**

    ***strace -f -e trace=openat -o "$log" "$app" >/dev/null 2>&1 &**

    ***pid=$!**

    ***sleep 5**

    ***kill "$pid" 2>/dev/null || true**

    ***wait "$pid" 2>/dev/null || true**

    ***info "Iconos pedidos por '$app':"**

    ***grep -oP '"'"$SRC_THEME"'/[^"]+"' "$log" 2>/dev/null \**

      ***| tr -d '"' | sort -u | sed 's/^/    /' || true**

  ***done**

  ***exit 0**

***fi**


***# ============================================================**

***#  Modo --restore**

***# ============================================================**

***if [[ "$RESTORE" -eq 1 ]]; then**

  ***latest="$(ls -1dt "$BACKUP_DIR"/* 2>/dev/null | head -n1 || true)"**

  ***[[ -n "$latest" ]] || die "No hay backups en $BACKUP_DIR"**

  ***info "Restaurando desde: $latest"**

  ***rm -rf "$DEST_THEME"**

  ***mkdir -p "$DEST_THEME"**

  ***tar xzf "$latest" -C "$DEST_THEME" --strip-components=1**

  ***info "Restaurado. Revisa tu .jwmrc si lo modificaste."**

  ***exit 0**

***fi**


***# ============================================================**

***#  1. Auditar iconos de .jwmrc**

***# ============================================================**

***info "Auditando iconos referenciados en $JWM_RC ..."**

***mapfile -t USED < <(grep -oP 'icon="\K[^"]+' "$JWM_RC" | sort -u)**

***[[ "${#USED[@]}" -gt 0 ]] || die "No se encontró ningún icon=\"...\" en $JWM_RC"**

***info "Encontrados ${#USED[@]} iconos en .jwmrc."**


***# ============================================================**

***#  2. Añadir iconos de apps (si se pidió)**

***# ============================================================**

***if [[ "${#APPS_TO_TRACE[@]}" -gt 0 ]]; then**

  ***command -v strace >/dev/null 2>&1 || die "strace no está instalado"**

  ***for app in "${APPS_TO_TRACE[@]}"; do**

    ***command -v "$app" >/dev/null 2>&1 || { aviso "No encuentro '$app', salto."; continue; }**

    ***log="/tmp/purgeicons-$app.log"**

    ***info "Trazando '$app' durante 5s para descubrir iconos ..."**

    ***strace -f -e trace=openat -o "$log" "$app" >/dev/null 2>&1 &**

    ***pid=$!**

    ***sleep 5**

    ***kill "$pid" 2>/dev/null || true**

    ***wait "$pid" 2>/dev/null || true**

    ***mapfile -t -O "${#APP_ICONS[@]}" APP_ICONS < <(**

      ***grep -oP '"'"$SRC_THEME"'/[^"]+"' "$log" 2>/dev/null | tr -d '"' | sort -u**

    ***)**

  ***done**

  ***info "Iconos extraídos de apps: ${#APP_ICONS[@]}"**

***fi**


***# ============================================================**

***#  3. Unir listas y clasificar**

***# ============================================================**

***declare -a ALL=()**

***ALL+=("${USED[@]}")**

***[[ "${#APP_ICONS[@]}" -gt 0 ]] && ALL+=("${APP_ICONS[@]}")**

***mapfile -t ALL < <(printf '%s\n' "${ALL[@]}" | sort -u)**


***declare -a IN_THEME=()**

***declare -a OUT_THEME=()**

***for icon in "${ALL[@]}"; do**

  ***if [[ "$icon" == "$SRC_THEME/"* ]]; then**

    ***IN_THEME+=("$icon")**

  ***else**

    ***OUT_THEME+=("$icon")**

  ***fi**

***done**


***info "Dentro de $SRC_THEME:      ${#IN_THEME[@]}"**

***info "Fuera del tema (ignorados): ${#OUT_THEME[@]}"**


***# Comprobar existencia**

***missing=0**

***for icon in "${IN_THEME[@]}"; do**

  ***[[ -f "$icon" ]] || { aviso "Falta en disco: $icon"; missing=$((missing+1)); }**

***done**

***[[ "$missing" -eq 0 ]] && info "Todos los iconos referenciados existen."**


***if [[ "$DRY_RUN" -eq 1 ]]; then**

  ***info "Modo --dry-run: no se modifica nada."**

  ***printf '%s\n' "${IN_THEME[@]}"**

  ***exit 0**

***fi**


***# ============================================================**

***#  4. Backup del tema anterior**

***# ============================================================**

***if [[ -d "$DEST_THEME" ]]; then**

  ***mkdir -p "$BACKUP_DIR"**

  ***stamp="$(date +%Y%m%d-%H%M%S)"**

  ***info "Backup del tema actual → $BACKUP_DIR/$stamp.tar.gz"**

  ***tar czf "$BACKUP_DIR/$stamp.tar.gz" -C "$(dirname "$DEST_THEME")" "$(basename "$DEST_THEME")"**

***fi**


***# ============================================================**

***#  5. Crear tema recortado**

***# ============================================================**

***info "Creando tema recortado en $DEST_THEME ..."**

***rm -rf "$DEST_THEME"**

***mkdir -p "$DEST_THEME"**


***if [[ -f "$SRC_THEME/index.theme" ]]; then**

  ***cp "$SRC_THEME/index.theme" "$DEST_THEME/index.theme"**

  ***sed -i 's/^Name=.*/Name=Papirus Mini/' "$DEST_THEME/index.theme"**

  ***if grep -q '^Inherits=' "$DEST_THEME/index.theme"; then**

    ***sed -i 's/^Inherits=.*/Inherits=hicolor/' "$DEST_THEME/index.theme"**

  ***else**

    ***printf '\nInherits=hicolor\n' >> "$DEST_THEME/index.theme"**

  ***fi**

  ***info "index.theme ajustado (Name=Papirus Mini, Inherits=hicolor)."**

***else**

  ***aviso "Sin index.theme en origen; se crea uno mínimo."**

  ***cat > "$DEST_THEME/index.theme" <<'EOF'**

***[Icon Theme]**

***Name=Papirus Mini**

***Comment=Tema recortado para JWM**

***Inherits=hicolor**

***Directories=**

***EOF**

***fi**


***# ============================================================**

***#  6. Copiar solo los iconos usados**

***# ============================================================**

***info "Copiando iconos ..."**

***copied=0**

***for icon in "${IN_THEME[@]}"; do**

  ***rel="${icon#"$SRC_THEME"/}"**

  ***dst="$DEST_THEME/$rel"**

  ***mkdir -p "$(dirname "$dst")"**

  ***cp -f "$icon" "$dst"**

  ***copied=$((copied+1))**

***done**

***info "Copiados $copied iconos."**


***# index.theme de subdirectorios**

***while IFS= read -r -d '' subidx; do**

  ***rel="${subidx#"$SRC_THEME"/}"**

  ***dst="$DEST_THEME/$rel"**

  ***[[ -e "$dst" ]] && continue**

  ***mkdir -p "$(dirname "$dst")"**

  ***cp -f "$subidx" "$dst"**

***done < <(find "$SRC_THEME" -name 'index.theme' -print0)**


***# ============================================================**

***#  7. Actualizar <IconPath> en .jwmrc**

***# ============================================================**

***info "Actualizando <IconPath> en $JWM_RC ..."**

***JWM_BACKUP="$JWM_RC.bak.$(date +%Y%m%d-%H%M%S)"**

***cp -f "$JWM_RC" "$JWM_BACKUP"**

***info "Backup de .jwmrc → $JWM_BACKUP"**


***python3 - "$JWM_RC" "$DEST_THEME" <<'PY'**

***import re, sys**

***path, dest = sys.argv[1], sys.argv[2]**

***with open(path, encoding="utf-8") as f:**

    ***txt = f.read()**


***new_block = (**

    ***"<IconPath>\n"**

    ***f"    {dest}\n"**

    ***"    /usr/share/icons/hicolor\n"**

    ***"    /usr/share/pixmaps\n"**

    ***"  </IconPath>"**

***)**

***txt2, n = re.subn(r"<IconPath>.*?</IconPath>", new_block, txt, flags=re.S)**

***if n == 0:**

    ***txt2 = txt.replace("</JWM>", new_block + "\n</JWM>")**

***with open(path, "w", encoding="utf-8") as f:**

    ***f.write(txt2)**

***print(f"[INFO]  <IconPath> actualizado ({n} bloque(s) reemplazado(s)).")**

***PY**


***# ============================================================**

***#  8. Actualizar tema GTK3**

***# ============================================================**

***info "Actualizando tema GTK3 en $GTK3_CONF ..."**

***mkdir -p "$(dirname "$GTK3_CONF")"**

***if [[ -f "$GTK3_CONF" ]]; then**

  ***if grep -q '^gtk-icon-theme-name' "$GTK3_CONF"; then**

    ***sed -i "s/^gtk-icon-theme-name=.*/gtk-icon-theme-name=$DEST_NAME/" "$GTK3_CONF"**

  ***elif grep -q '^\[Settings\]' "$GTK3_CONF"; then**

    ***sed -i "/^\[Settings\]/a gtk-icon-theme-name=$DEST_NAME" "$GTK3_CONF"**

  ***else**

    ***printf '\n[Settings]\ngtk-icon-theme-name=%s\n' "$DEST_NAME" >> "$GTK3_CONF"**

  ***fi**

***else**

  ***printf '[Settings]\ngtk-icon-theme-name=%s\n' "$DEST_NAME" > "$GTK3_CONF"**

***fi**

***info "GTK3 → $DEST_NAME"**


***# ============================================================**

***#  9. Actualizar tema GTK2**

***# ============================================================**

***info "Actualizando tema GTK2 en $GTK2_CONF ..."**

***if [[ -f "$GTK2_CONF" ]]; then**

  ***if grep -q 'gtk-icon-theme-name' "$GTK2_CONF"; then**

    ***sed -i "s/gtk-icon-theme-name=.*/gtk-icon-theme-name=\"$DEST_NAME\"/" "$GTK2_CONF"**

  ***else**

    ***printf '\ngtk-icon-theme-name="%s"\n' "$DEST_NAME" >> "$GTK2_CONF"**

  ***fi**

***else**

  ***printf 'gtk-icon-theme-name="%s"\n' "$DEST_NAME" > "$GTK2_CONF"**

***fi**

***info "GTK2 → $DEST_NAME"**


***# ============================================================**

***#  10. Caché de iconos**

***# ============================================================**

***if command -v gtk-update-icon-cache >/dev/null 2>&1; then**

  ***info "Actualizando caché de iconos ..."**

  ***gtk-update-icon-cache -f -t "$DEST_THEME" 2>/dev/null || aviso "No se pudo actualizar la caché (no crítico)."**

***fi**


***# ============================================================**

***#  11. Validar JWM**

***# ============================================================**

***if command -v jwm >/dev/null 2>&1; then**

  ***info "Validando $JWM_RC ..."**

  ***if jwm -p -f "$JWM_RC" 2>/tmp/purgeicons-jwm.err; then**

    ***info "Configuración de JWM válida."**

  ***else**

    ***aviso "JWM reportó problemas:"**

    ***cat /tmp/purgeicons-jwm.err**

  ***fi**

***fi**


***# ============================================================**

***#  Resumen**

***# ============================================================**

***echo**

***info "=========================================="**

***info " Tema recortado: $DEST_THEME"**

***info " Iconos copiados: $copied"**

***info " Backup .jwmrc:  $JWM_BACKUP"**

***info " Backup tema:    $BACKUP_DIR (si existía)"**

***info "=========================================="**

***info "Reinicia JWM:  jwm -restart"**

***info "Restaurar:     purgeicons --restore"**
```

