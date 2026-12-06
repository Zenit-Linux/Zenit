#!/bin/sh
# Domyślna tapeta Zenit Linux (Wallpaper6.png) — hook chroot, uruchamiany po nałożeniu includes.chroot i po etapie instalatora.
# Tapety leżą w includes.chroot/usr/share/wallpapers/ (nakładka trafia do rootfs → squashfs → system zainstalowany przez
# Calamares). NIE w after.packages/: zlb traktuje ten katalog wyłącznie jako skrypty (podkatalogi i pliki PNG pomija),
# więc tapety położone tam nigdy nie trafiały do obrazu.
set -eu
WP=/usr/share/wallpapers/Wallpaper6.png

if [ ! -f "$WP" ]; then
    echo "BŁĄD: brak $WP w obrazie — sprawdź includes.chroot/usr/share/wallpapers/" >&2
    exit 1
fi
chmod 0755 /usr/share/wallpapers
chmod 0644 /usr/share/wallpapers/Wallpaper*.png

# systemowe ustawienia tapety dla środowisk graficznych (dostarcza je repozytorium Installer: dist/usr/lib/zenit/wallpaper-setup;
# przy installer.mode=none nie ma instalatora ani środowiska, więc nie ma czego ustawiać)
if [ -f /usr/lib/zenit/wallpaper-setup ]; then
    sh /usr/lib/zenit/wallpaper-setup
else
    echo "uwaga: brak /usr/lib/zenit/wallpaper-setup (installer.mode=none?) — pominięto konfigurację tapety środowisk" >&2
fi
