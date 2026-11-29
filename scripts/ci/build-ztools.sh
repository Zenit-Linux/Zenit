#!/usr/bin/env bash
# Budowa toolchainu Z# ZE ŹRÓDEŁ (ztools_source=source).
#
#   build-ztools.sh ORG KATALOG_WYJŚCIOWY [REF]
#
# Zmienne: ZS_HOME (katalog Z-Sharp — wymagane), ZTOOLS_SEED_VERSION (domyślnie 0.0.1),
#          SRC_ROOT (domyślnie /opt/ztools-src), SEED_DIR (domyślnie /opt/ztools-seed)
#
# Dla zzc, zsc i zst pobierana jest binarka-ziarno w wersji $ZTOOLS_SEED_VERSION (ścisłe: brak = błąd),
# następnie narzędzie jest budowane ze źródeł (repozytorium ORG/<narzędzie>, gałąź/tag REF):
#   zzc : ziarno zzc kompiluje src/main.zsharp                       (wymaga tylko gcc)
#   zst : ziarno zst `--to c` → cc                                   (fallback: świeży zzc)
#   zsc : ziarno zsc `build` (backend LLVM >= 21)                    (fallback: świeży zzc)
#   zsi : zawsze świeży zzc (zsi buduje się ze źródeł przy użyciu zzc)
# Wynik: KATALOG/{zzc,zst,zsc,zsi} + KATALOG/<narzędzie>.version. Nie wymaga bitu +x (wołaj przez bash).
set -euo pipefail
org="${1:?org}"; out="${2:?katalog wyjściowy}"; ref="${3:-main}"
: "${ZS_HOME:?ZS_HOME (katalog Z-Sharp) jest wymagane}"
seedver="${ZTOOLS_SEED_VERSION:-0.0.1}"
src="${SRC_ROOT:-/opt/ztools-src}"; seed="${SEED_DIR:-/opt/ztools-seed}"
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CC="${CC:-cc}"
mkdir -p "$out" "$seed" "$src"
export ZS_HOME
log() { echo "[ztools] $*" >&2; }
warn() { echo "::warning::[ztools] $*" >&2; }

# ── 1. ziarna (wersja $seedver) ──
for t in zzc zsc zst; do
  bash "$here/fetch-tool.sh" "$org" "$t" "$seed" "$seedver" >/dev/null \
    || { echo "::error::brak ziarna ${t} ${seedver} (https://github.com/${org}/${t}/releases) — nie można budować ze źródeł. Użyj ztools_source=release albo opublikuj wydanie ${seedver}." >&2; exit 1; }
done

# ── 2. źródła ──
for t in zzc zsc zst zsi; do
  rm -rf "$src/$t"
  git clone --depth 1 --branch "$ref" "https://github.com/${org}/${t}.git" "$src/$t" >&2 \
    || { echo "::error::nie można sklonować ${org}/${t} (ref: ${ref})" >&2; exit 1; }
  ln -sfn "$ZS_HOME" "$src/$t/Z-Sharp"       # zależność [dependencies] Z-Sharp = { path = "Z-Sharp" }
done

tver() { awk '/^\[/{sec=$0} sec=="[package]" && /^version[[:space:]]*=/{gsub(/^[^"]*"|".*$/,""); print; exit}' "$src/$1/Z#.toml"; }
smoke() { "$out/$1" --version >/dev/null 2>&1 || { echo "::error::[ztools] zbudowany $1 nie uruchamia się (--version)" >&2; return 1; }; }
mark() { printf '%s\n' "$(tver "$1")" > "$out/$1.version"; log "$1 $(tver "$1") zbudowany ze źródeł ($2)"; }

# ── 3. zzc (ziarno zzc) — fundament reszty, błąd jest fatalny ──
log "zzc ← ziarno zzc ${seedver}"
"$seed/zzc" "$src/zzc/src/main.zsharp" -o "$out/zzc" >&2
chmod +x "$out/zzc"; smoke zzc; mark zzc "ziarno zzc"
ZZC="$out/zzc"

# ── 4. zst (ziarno zst → C → cc), fallback zzc ──
build_zst_seed() {
  "$seed/zst" --to c "$src/zst/src/main.zsharp" -o "$src/zst.c" >&2 \
    && $CC -O1 -w -std=gnu11 "$src/zst.c" -o "$out/zst" -lm -ldl >&2
}
log "zst ← ziarno zst ${seedver}"
if build_zst_seed && chmod +x "$out/zst" && smoke zst; then mark zst "ziarno zst → C"
else
  warn "zst: budowa ziarnem nie powiodła się — buduję świeżym zzc"
  "$ZZC" "$src/zst/src/main.zsharp" -o "$out/zst" >&2; chmod +x "$out/zst"; smoke zst; mark zst "zzc (fallback)"
fi

# ── 5. zsc (ziarno zsc, LLVM >= 21), fallback zzc ──
log "zsc ← ziarno zsc ${seedver}"
if "$seed/zsc" build "$src/zsc/src/main.zsharp" -o "$out/zsc" >&2 && chmod +x "$out/zsc" && smoke zsc; then mark zsc "ziarno zsc (LLVM)"
else
  warn "zsc: ziarno ${seedver} nie zbudowało obecnych źródeł zsc (zbyt stare lub brak LLVM >= 21) — buduję świeżym zzc (oczekiwane)"
  rm -f "$out/zsc"
  "$ZZC" "$src/zsc/src/main.zsharp" -o "$out/zsc" >&2; chmod +x "$out/zsc"; smoke zsc; mark zsc "zzc (fallback)"
fi

# ── 6. zsi (zawsze zzc) ──
log "zsi ← zzc (świeżo zbudowany)"
"$ZZC" "$src/zsi/src/main.zsharp" -o "$out/zsi" >&2; chmod +x "$out/zsi"; smoke zsi; mark zsi "zzc"

log "gotowe: $(ls "$out" | tr '\n' ' ')"
