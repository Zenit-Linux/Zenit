#!/usr/bin/env bash
# Pobiera binarkę narzędzia Z# z wydania GitHub:
#   https://github.com/<org>/<narzędzie>/releases/download/<wersja>/<narzędzie>
#
#   fetch-tool.sh ORG NARZĘDZIE KATALOG_DOCELOWY [WERSJA]
#
# Wersja (kolejność):
#   1. argument 4 (jawna wersja — TRYB ŚCISŁY: brak wydania = błąd, bez zastępstw),
#   2. pole [package] version z Z#.toml (gałąź main) repozytorium narzędzia.
# Gdy wydanie dla wersji z Z#.toml nie istnieje (np. main ma 0.1.0, a opublikowano tylko v0.0.1), skrypt NIE kończy się
# błędem, tylko próbuje kolejno (z ostrzeżeniem):  wersja zapasowa $ZS_FALLBACK_VERSION (domyślnie 0.0.1)  →  „latest release”.
# Tag wydania bywa "1.2.3" albo "v1.2.3" — próbowane są oba.
# ZS_FALLBACK_VERSION= (puste) wyłącza zastępstwa — dla narzędzi, których stare wydanie jest niezgodne (zlb).
# Zapisuje KATALOG/NARZĘDZIE (chmod +x) oraz KATALOG/NARZĘDZIE.version (faktycznie pobrana wersja; "latest" gdy z latest);
# na stdout wypisuje użytą wersję. Skrypt nie wymaga bitu wykonywalności: wołaj go przez `bash fetch-tool.sh`.
set -euo pipefail
org="${1:?org}"; tool="${2:?narzędzie}"; dest="${3:?katalog}"; ver="${4:-}"
fallback="${ZS_FALLBACK_VERSION-0.0.1}"   # ustawione-ale-puste = brak zastępstw (jak tryb ścisły)
strict=0
[ -n "$ver" ] && strict=1

if [ -z "$ver" ]; then
  toml="$(curl -fsSL --retry 3 "https://raw.githubusercontent.com/${org}/${tool}/main/Z%23.toml")" \
    || { echo "nie można pobrać Z#.toml repozytorium ${org}/${tool}" >&2; exit 1; }
  ver="$(printf '%s\n' "$toml" | awk '/^\[/{sec=$0} sec=="[package]" && /^version[[:space:]]*=/{gsub(/^[^"]*"|".*$/,""); print; exit}')"
  [ -n "$ver" ] || { echo "Z#.toml ${tool}: brak [package] version" >&2; exit 1; }
fi
ver="${ver#v}"
mkdir -p "$dest"
tmp="$(mktemp)"; trap 'rm -f "$tmp"' EXIT

# pobiera URL do $tmp i sprawdza, że to binarka ELF (a nie strona HTML/komunikat błędu)
try_url() {
  curl -fsSL --retry 3 -o "$tmp" "$1" 2>/dev/null || return 1
  [ -s "$tmp" ] || return 1
  [ "$(head -c4 "$tmp" | od -An -tx1 | tr -d ' \n')" = "7f454c46" ] || { echo "uwaga: $1 nie jest binarką ELF" >&2; return 1; }
  install -m 0755 "$tmp" "${dest}/${tool}"
}
save() { # wersja, url
  printf '%s\n' "$1" > "${dest}/${tool}.version"
  echo "pobrano ${tool} ${1} z ${2}" >&2
  printf '%s\n' "$1"
}

tried=()
versions=("$ver")
if [ "$strict" = 0 ] && [ -n "$fallback" ] && [ "${fallback#v}" != "$ver" ]; then versions+=("${fallback#v}"); fi
for v in "${versions[@]}"; do
  for tag in "$v" "v$v"; do
    url="https://github.com/${org}/${tool}/releases/download/${tag}/${tool}"
    tried+=("$url")
    if try_url "$url"; then
      [ "$v" = "$ver" ] || echo "::warning::${tool}: brak wydania ${ver} — użyto wersji zapasowej ${v} (opublikuj wydanie ${ver} albo ustaw jawną wersję)" >&2
      save "$v" "$url"; exit 0
    fi
  done
done

if [ "$strict" = 0 ] && [ -n "$fallback" ]; then
  url="https://github.com/${org}/${tool}/releases/latest/download/${tool}"
  tried+=("$url")
  if try_url "$url"; then
    echo "::warning::${tool}: brak wydań ${ver} i ${fallback} — użyto „latest release”" >&2
    save "latest" "$url"; exit 0
  fi
fi

echo "nie udało się pobrać ${tool} ${ver}. Próbowano:" >&2
printf '  %s\n' "${tried[@]}" >&2
echo "Wydania: https://github.com/${org}/${tool}/releases — opublikuj wydanie albo użyj ztools_source=source." >&2
exit 1
