#!/usr/bin/env bash
# Pobiera binarkę narzędzia Z# z wydania GitHub:
#   https://github.com/<org>/<narzędzie>/releases/download/<wersja>/<narzędzie>
# Wersja: argument 4, a gdy pusty — pole `version` z sekcji [package] pliku Z#.toml (gałąź main) repozytorium narzędzia.
# Tag wydania bywa "1.2.3" albo "v1.2.3" — próbowane są oba.
#
#   fetch-tool.sh ORG NARZĘDZIE KATALOG_DOCELOWY [WERSJA]
# Zapisuje KATALOG/NARZĘDZIE (chmod +x) oraz KATALOG/NARZĘDZIE.version; wersję wypisuje na stdout.
set -euo pipefail
org="${1:?org}"; tool="${2:?narzędzie}"; dest="${3:?katalog}"; ver="${4:-}"

if [ -z "$ver" ]; then
  toml="$(curl -fsSL --retry 3 "https://raw.githubusercontent.com/${org}/${tool}/main/Z%23.toml")" \
    || { echo "nie można pobrać Z#.toml repozytorium ${org}/${tool}" >&2; exit 1; }
  ver="$(printf '%s\n' "$toml" | awk '/^\[/{sec=$0} sec=="[package]" && /^version[[:space:]]*=/{gsub(/^[^"]*"|".*$/,""); print; exit}')"
  [ -n "$ver" ] || { echo "Z#.toml ${tool}: brak [package] version" >&2; exit 1; }
fi
ver="${ver#v}"
mkdir -p "$dest"
for tag in "$ver" "v$ver"; do
  url="https://github.com/${org}/${tool}/releases/download/${tag}/${tool}"
  if curl -fsSL --retry 3 -o "${dest}/${tool}" "$url"; then
    chmod +x "${dest}/${tool}"
    printf '%s\n' "$ver" > "${dest}/${tool}.version"
    echo "pobrano ${tool} ${ver} z ${url}" >&2
    printf '%s\n' "$ver"
    exit 0
  fi
done
echo "nie udało się pobrać ${tool} ${ver} (próbowano tagów ${ver} i v${ver})" >&2
exit 1
