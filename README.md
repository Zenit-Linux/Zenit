# Zenit

Kod źródłowy dystrybucji **Zenit Linux** — system oparty na **openSUSE** (głównie Tumbleweed; do wyboru także Slowroll i Leap),
budowany narzędziem [zlb](https://github.com/Zenit-Linux/zlb), z instalatorem [Installer](https://github.com/Zenit-Linux/Installer)
(Calamares + moduły w Z#) i wbudowanym interpreterem [Z#](https://github.com/Zenit-Linux/Z-Sharp) (`zsi`).

## Budowa w GitHub Actions

*Actions → Zenit Linux ISO → Run workflow*. Wybory (każdy to klucz manifestu `zlb.toml`, nadpisywany przez `zlb build --set`):

| Wybór | Opcje | Co robi |
|---|---|---|
| `installer_mode` | `fullscreen` · `live-desktop` · `none` | **fullscreen** – po starcie od razu pełnoekranowy instalator *zamiast* środowiska graficznego. **live-desktop** – tryb live ze środowiskiem graficznym + instalator jako skrót. **none** – bez instalatora. Używana jest gotowa konfiguracja z repo Installer (`dist/`). |
| `desktop` | `none` + 22 środowiska (plasma, gnome, xfce, …) | Środowisko trybu live. **Tylko dla `live-desktop`** (wtedy wymagane); przy `fullscreen`/`none` musi zostać `none` — workflow zgłasza błąd, bo środowisko wybiera wtedy użytkownik w instalatorze. |
| `ztools_source` | `release` · `source` | Skąd toolchain Z# (`zzc`, `zsc`, `zst`, `zsi`). **release** – gotowe binarki z wydań; gdy wydanie o wersji z `Z#.toml` nie istnieje (np. `main` ma 0.1.0, a opublikowano tylko `v0.0.1`), używana jest wersja zapasowa `ztools_seed_version`, a w ostateczności „latest release”. **source** – pobiera binarki-ziarna `ztools_seed_version` (0.0.1) narzędzi `zzc`, `zsc`, `zst` i buduje każde ze źródeł (`ztools_ref`); `zsi` buduje świeży `zzc`. |
| `ztools_ref` | tekst (`main`) | Gałąź/tag repozytoriów `zzc`, `zsc`, `zst`, `zsi` (tylko `source`). |
| `ztools_seed_version` | tekst (`0.0.1`) | Wersja ziaren (`source`) / wersja zapasowa (`release`). |
| `zlb_source` | `source` (domyślnie) · `release` | **source** – klonuje `https://github.com/Zenit-Linux/zlb.git` (`zlb_ref`) i buduje `zzc`. **release** – pobiera `…/zlb/releases/download/<zlb_version>/zlb`; bez zastępstw, bo zlb 0.1.0 z v0.0.1 odrzuca manifest tej dystrybucji — brak wydania = czytelny błąd. |
| `zlb_version` | tekst | Wersja wydania zlb (dla `release`). Puste = pole `version` z `Z#.toml` repo zlb. |
| `base` | `tumbleweed` · `leap` · `slowroll` | Baza openSUSE (repozytoria, pakiet wydania). Dla `leap` podaj też `leap_version` (np. `16.0`). |
| `mode` | `normal` · `atomic` | **normal** – mutowalny. **atomic** – niemutowalny: root tylko do odczytu, zmiany przez `transactional-update` (`zenit-atomic`), migawki snapper. |
| `atomic_name` | tekst | Nazwa **sekretu lub zmiennej repozytorium** wymaganej dla `mode=atomic`; puste = `ZENIT_ATOMIC`. |
| `init` | `zenitd` · `systemd` | Init systemu. |

### Tryb atomic: sekret/zmienna

Przed uruchomieniem utwórz w repozytorium *Settings → Secrets and variables → Actions* sekret **albo** zmienną o nazwie z `atomic_name`
(domyślnie `ZENIT_ATOMIC`; sekret ma pierwszeństwo). Bez niej workflow kończy się błędem z tą instrukcją.
Wartość jest kluczem **podpisu obrazu**: obok ISO powstaje `*.atomic.sig` = HMAC-SHA256 z pliku `*.sha256`
(`openssl dgst -sha256 -hmac "$WARTOŚĆ" zenit-….iso.sha256`). Wartość nie trafia do obrazu ani do logów.
*(To moja interpretacja wymagania; jeśli sekret ma służyć czemuś innemu — zmiana jest w `zlb` → `outputs.zsharp` i `scripts/ci/build.sh`.)*

### Co robi workflow

1. `scripts/ci/validate.sh` — sprawdza kombinacje wyborów i obecność sekretu.
2. Kontener openSUSE (`--privileged`): Tumbleweed dla tumbleweed/slowroll, `leap:<wersja>` dla Leap (nadpisanie: `host_image`).
3. Klonuje Z-Sharp (`ZS_HOME`). Toolchain Z# zależnie od `ztools_source`:
   * `release` — `scripts/ci/fetch-tool.sh` pobiera `zzc`, `zsi`, `zsc` z `releases/download/<wersja>/<narzędzie>` (wersja z `Z#.toml`; tagi `X.Y.Z` i `vX.Y.Z`;
     brak wydania → wersja zapasowa → latest; plik musi być binarką ELF),
   * `source` — `scripts/ci/build-ztools.sh`: ziarna 0.0.1 → budowa `zzc`, `zst`, `zsc` ze źródeł (zst/zsc: gdy budowa ziarnem zawiedzie, fallback na świeży `zzc`), `zsi` przez `zzc`.
   Potem buduje `z#` (dla zenitd) i pobiera/buduje `zlb`. Skrypty są wołane przez `bash`, więc nie zależą od bitu wykonywalnego.
4. `zlb check` → `zlb build` → `zlb verify`; wynik (`.iso`, `.sha256`, `.packages`, `.atomic.sig`) trafia do artefaktów.

## Interpreter Z# w systemie

Każdy obraz dostaje `/usr/bin/zsi` i `/usr/bin/zsc` (zsi kompiluje natywnie przez zsc), rdzeń Z-Sharp w `/usr/share/z-sharp`
(`ZS_HOME` z `/etc/profile.d/z-sharp.sh`) oraz toolchain (LLVM, gcc) — dlatego skrypty `#!/usr/bin/zsi` (m.in. instalatora) działają
w systemie live i po instalacji. Wersje zapisuje `/etc/zenit/ztools.conf`.

## Budowa lokalna

```sh
# host openSUSE z narzędziami z `zlb doctor`, root albo kontener --privileged
sudo zlb build --set distro.base=leap --set distro.base_version=16.0 --set installer.mode=live-desktop --set desktop.id=xfce
```

## Struktura

```
zlb.toml                  manifest (domyślnie: Tumbleweed, zenitd, instalator fullscreen)
packages/zlb.list         pakiety obrazu (warunki [base=…] [mode=…] [atomic=…] [desktop=…])
includes.chroot/          pliki nakładane na system
hooks/, after.packages/   skrypty w chroot / na hoście (TYLKO skrypty — pliki systemowe idą do includes.chroot/)
scripts/ci/               skrypty workflow (validate / fetch-tool / build-ztools / build)
.github/workflows/build.yml
```

## Tapety

Tapety leżą w `includes.chroot/usr/share/wallpapers/` (`Wallpaper.png`, `Wallpaper1…6.png`), więc trafiają do rootfs, do
squashfs obrazu live i — przez `unpackfs` Calamaresa — do zainstalowanego systemu. **Nie umieszczaj ich w `after.packages/`:** zlb
traktuje ten katalog wyłącznie jako skrypty (skan bez rekurencji), więc pliki z podkatalogów nigdy nie trafiały do obrazu
(`scripts/ci/validate.sh` i `zlb check` ostrzegają przed takim układem).

**Domyślna tapeta: `Wallpaper6.png`** w każdym środowisku (wybór w `/etc/zenit/wallpaper.conf` z repozytorium Installer, klucz `DEFAULT_WALLPAPER`):

1. `hooks/60-wallpaper.sh` (chroot, po instalatorze) sprawdza, że tapeta jest w obrazie (brak = błąd budowy) i uruchamia `/usr/lib/zenit/wallpaper-setup` — systemowe ustawienia dla trybu live-desktop;
2. instalator (moduł Calamares `zenitwallpaper`, po `zenitdesktopjob`) dokopiuje tapety, gdyby ich zabrakło, i ponawia `wallpaper-setup` po zainstalowaniu wybranych środowisk;
3. przy pierwszym logowaniu użytkownika `zenit-wallpaper` ustawia tapetę natywnie dla danego środowiska (jednorazowo, potem nie nadpisuje wyboru użytkownika).

Szczegóły i lista środowisk: README repozytorium Installer, sekcja „Domyślna tapeta”.

## Powłoka: fish, fastfetch, bash

`packages/zlb.list` instaluje `fish` i `fastfetch`; `zlb.toml` ustawia fisha jako powłokę roota (`users.root_shell`) i konta live (`live.shell`) — wymaga zlb z tymi
kluczami (gdy fisha nie ma w obrazie, zlb ostrzega i zostawia `/bin/bash`). fish nie czyta `/etc/profile.d/*.sh`, więc `ZS_HOME` i ścieżki snap/flatpak ustawia
`includes.chroot/etc/fish/conf.d/zenit-env.fish`. `?flatpak ?snapd` są w obrazie opcjonalnie (instalator doinstaluje je w systemie docelowym, jeśli ich brak).

**Bash zostaje w systemie** — świadomie: wymagają go `dracut` (initramfs i aktualizacje jądra) oraz skrypty rpm (`/bin/sh`), a zlb woła go w chroocie przy każdym etapie.
`hooks/pre-image/80-nobash.host` próbuje go usunąć bezpiecznie (`rpm -e` bez `--nodeps`, tylko gdy `/bin/sh` nie należy do pakietu bash i nic go nie wymaga) i zapisuje wynik
w `/etc/zenit/shell-status`; na openSUSE odmówi, więc nic się nie zepsuje.

## Firmware i sprzęt

`packages/zlb.list` zawiera `kernel-firmware-all` oraz długą listę pakietów **opcjonalnych** (`?nazwa`): firmware dźwięku/Bluetooth/modemów,
mikrokody, narzędzia sprzętowe (hwinfo, fwupd, smartmontools, nvme-cli…), NTFS/exFAT/F2FS/LVM/RAID/LUKS, Mesa + Vulkan + VA-API,
sterowniki X11 starszych kart, PipeWire/ALSA (UCM), CUPS/SANE, narzędzia gości VM (VMware, QEMU, VirtualBox, Hyper-V) i czcionki.
Pakiet opcjonalny, którego nie ma w danej bazie (Tumbleweed/Slowroll/Leap), kończy się ostrzeżeniem w logu, a nie błędem budowy.
**Wymaga zlb z obsługą `?`** (zmiana w repozytorium zlb: `pkglist.zsharp`, `packages.zsharp`) — wypchnij oba repozytoria razem.
Zamknięte sterowniki NVIDIA nie są w repozytoriach openSUSE; obraz używa nouveau/Mesa.

## Aplikacje domyślne (instalowane przez instalator)

Firefox **nie** jest instalowany. Instalator (moduł `zenitapps` w repozytorium Installer) doinstalowuje i ustawia jako domyślne:
przeglądarka **Midori**, terminal **kitty**, edytor **CudaText**, monitorowanie **Monitorix**, zdjęcia **nomacs**, filmy **mpv**,
muzyka **DeaDBeeF**, pliki **PCManFM**, dokumenty **LibreOffice**, archiwa **PeaZip**. Szczegóły i kolejność prób (rpm → Flatpak →
tarball) w README repozytorium Installer.

## Do zweryfikowania przy pierwszej budowie

* Adresy repozytoriów Leap/Slowroll i nazwa pakietu wydania Leap 16 (`Leap-release`) — `zlb build --dry-run -v`.
* Nazwy pakietów toolchainu LLVM (`llvm clang lld`), wymaganego przez `zsc`, oraz istnienie binarki `zsc` w wydaniach (bez niej obraz dostaje tylko `zsi`).
* Obraz kontenera Leap (`registry.opensuse.org/opensuse/leap:<wersja>`) i działanie `zenitd` na graphical.target.
* Wariant atomowy i zenitd w instalatorze nie były uruchamiane na prawdziwym sprzęcie/VM.

## Konta w obrazie live

| konto | hasło |
|---|---|
| `live` (autologin SDDM, konsola tty) | `live` |
| `root` | `zenit` |

Hasła są jawne (obraz live); zmień je w `zlb.toml` (`[live] password_hash`, `[users] root_password_hash`, hash: `openssl passwd -6`). Zainstalowany system dostaje własne hasło roota z instalatora.

> **Autologin SDDM na openSUSE:** zlb zapisuje `DISPLAYMANAGER_AUTOLOGIN="live"` w `/etc/sysconfig/displaymanager` (łatka openSUSE w SDDM ignoruje samo `User=` w `sddm.conf.d`). Diagnostyka na żywym obrazie: `zenit-diag sddm`.
