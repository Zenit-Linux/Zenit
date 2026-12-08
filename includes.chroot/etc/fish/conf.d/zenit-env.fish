# Zenit Linux — środowisko dla fish.
# fish nie czyta /etc/profile.d/*.sh (tam sh ustawia zmienne dla basha/sh), więc to, czego Zenit potrzebuje, jest tutaj:
# rdzeń Z# (zsi/zsc/zzc) oraz ścieżki programów z Snap i Flatpak. Plik jest czytany przy każdym starcie fish.
if test -d /usr/share/z-sharp; and not set -q ZS_HOME
    set -gx ZS_HOME /usr/share/z-sharp
end

for d in /usr/local/bin /snap/bin /var/lib/flatpak/exports/bin
    if test -d $d; and not contains -- $d $PATH
        set -gx PATH $PATH $d
    end
end
