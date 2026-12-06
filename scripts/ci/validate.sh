#!/usr/bin/env bash
# Walidacja wyborów z workflow (uruchamiana na runnerze przed budową). Zmienne wejściowe:
#   INSTALLER_MODE DESKTOP BASE LEAP_VERSION MODE ATOMIC_NAME ATOMIC_VALUE ZLB_SOURCE ZLB_VERSION INIT ZTOOLS_SOURCE
# Wypisuje na stdout (do $GITHUB_OUTPUT): atomic=true|false, atomic_name=<nazwa>.
set -euo pipefail
err() { echo "::error::$*"; exit 1; }

# domyślna tapeta musi być w nakładce includes.chroot (after.packages to katalog skryptów — pliki z podkatalogów zlb pomija)
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
[ -f "$root/includes.chroot/usr/share/wallpapers/Wallpaper6.png" ] || err "brak includes.chroot/usr/share/wallpapers/Wallpaper6.png — domyślna tapeta Zenit Linux musi być w nakładce includes.chroot, a nie w after.packages."
if [ -d "$root/after.packages" ] && [ -n "$(find "$root/after.packages" -mindepth 1 -type d 2>/dev/null)" ]; then
  err "after.packages/ zawiera podkatalogi — zlb traktuje ten katalog wyłącznie jako skrypty i je pomija. Pliki systemowe (np. tapety) umieść w includes.chroot/."
fi

case "$INSTALLER_MODE" in fullscreen|live-desktop|none) ;; *) err "installer_mode: fullscreen | live-desktop | none";; esac
DESKTOP="${DESKTOP:-none}"
if [ "$INSTALLER_MODE" = "live-desktop" ]; then
  [ "$DESKTOP" != "none" ] || err "installer_mode=live-desktop wymaga wyboru środowiska graficznego (desktop)."
else
  [ "$DESKTOP" = "none" ] || err "desktop='$DESKTOP' jest dostępne tylko dla installer_mode=live-desktop. Przy '$INSTALLER_MODE' ustaw desktop=none — środowisko wybiera użytkownik w instalatorze."
fi

case "$BASE" in tumbleweed|slowroll) ;; leap) [[ "${LEAP_VERSION:-}" =~ ^[0-9]+\.[0-9]+$ ]] || err "base=leap wymaga leap_version w formacie X.Y (np. 16.0).";; *) err "base: tumbleweed | slowroll | leap";; esac
case "$INIT" in zenitd|systemd) ;; *) err "init: zenitd | systemd";; esac
case "$ZLB_SOURCE" in release|source) ;; *) err "zlb_source: release | source";; esac
case "${ZTOOLS_SOURCE:-release}" in release|source) ;; *) err "ztools_source: release | source";; esac

atomic=false
name="${ATOMIC_NAME:-}"; [ -n "$name" ] || name="ZENIT_ATOMIC"
[[ "$name" =~ ^[A-Za-z_][A-Za-z0-9_]*$ ]] || err "atomic_name: nazwa sekretu/zmiennej (litery, cyfry, _), jest '$name'."
case "$MODE" in
  normal) ;;
  atomic)
    atomic=true
    [ -n "${ATOMIC_VALUE:-}" ] || err "Tryb atomic wymaga sekretu albo zmiennej repozytorium o nazwie '$name' (Settings → Secrets and variables → Actions → New repository secret/variable). Wartość służy do podpisania obrazu (.atomic.sig); nie trafia do obrazu."
    ;;
  *) err "mode: normal | atomic";;
esac
echo "atomic=$atomic"
echo "atomic_name=$name"
