#!/usr/bin/env bash
# Budowa obrazu Zenit Linux WEWNĄTRZ kontenera openSUSE (--privileged). Uruchamiane przez workflow:
#   docker run --privileged -v "$PWD":/work -e … <obraz openSUSE> bash /work/scripts/ci/build.sh
# Zmienne: BASE LEAP_VERSION INIT INSTALLER_MODE DESKTOP ATOMIC(true|false) ZLB_SOURCE(release|source)
#          ZLB_VERSION ZLB_REF ZLB_ATOMIC_SECRET(opcjonalnie) ZENIT_VERSION(opcjonalnie) ORG(Zenit-Linux)
#          ZTOOLS_SOURCE(release|source) ZTOOLS_REF ZTOOLS_SEED_VERSION  — skąd brać zzc/zsc/zst/zsi (patrz niżej)
# Skrypty pomocnicze są wołane przez `bash` — nie zależą od bitu wykonywalnego (zip/web-upload go gubi).
set -euo pipefail
cd /work
ORG="${ORG:-Zenit-Linux}"
CI=/work/scripts/ci
ZTOOLS_SOURCE="${ZTOOLS_SOURCE:-release}"
ZTOOLS_REF="${ZTOOLS_REF:-main}"
export ZTOOLS_SEED_VERSION="${ZTOOLS_SEED_VERSION:-0.0.1}"
export ZS_FALLBACK_VERSION="$ZTOOLS_SEED_VERSION"   # wersja zapasowa dla fetch-tool.sh, gdy brak wydania z Z#.toml
say() { echo "::group::$*"; }
end() { echo "::endgroup::"; }

say "Narzędzia hosta (zypper)"
zypper --non-interactive --gpg-auto-import-keys refresh || true
zypper --non-interactive install --no-recommends \
  bash coreutils util-linux findutils gawk grep sed tar gzip zstd which git curl ca-certificates ca-certificates-mozilla \
  gcc make rpm zypper squashfs xorriso dosfstools mtools gpg2 \
  grub2 grub2-i386-pc grub2-x86_64-efi shim
end

say "Z-Sharp (stdlib + runtime; ZS_HOME)"
git clone --depth 1 "https://github.com/${ORG}/Z-Sharp.git" /opt/Z-Sharp
export ZS_HOME=/opt/Z-Sharp
end

mkdir -p /opt/ztools
if [ "$ZTOOLS_SOURCE" = "source" ]; then
  say "toolchain Z# ZE ŹRÓDEŁ (ziarno ${ZTOOLS_SEED_VERSION}, ref ${ZTOOLS_REF}): zzc zst zsc zsi"
  # LLVM >= 21 tylko po to, by zsc mógł zbudować się własnym ziarnem; brak = fallback na zzc (nie przerywa)
  zypper --non-interactive install --no-recommends llvm clang lld || echo "::warning::nie zainstalowano LLVM — zsc zostanie zbudowany przez zzc"
  bash "$CI/build-ztools.sh" "$ORG" /opt/ztools "$ZTOOLS_REF"
  install -m 0755 /opt/ztools/zzc /usr/local/bin/zzc
  TOOLS="zsi,zsc"
  end
else
  say "zzc (gotowa binarka z wydania; wersja z Z#.toml, a gdy brak wydania — ${ZTOOLS_SEED_VERSION}/latest)"
  bash "$CI/fetch-tool.sh" "$ORG" zzc /usr/local/bin
  end

  say "zsi + zsc dla obrazu (interpreter Z# wbudowany w system)"
  bash "$CI/fetch-tool.sh" "$ORG" zsi /opt/ztools
  TOOLS="zsi"
  if bash "$CI/fetch-tool.sh" "$ORG" zsc /opt/ztools; then TOOLS="zsi,zsc"; else echo "::warning::brak binarki zsc w wydaniach — obraz dostanie tylko zsi (zsi bez zsc nie skompiluje skryptów; moduł instalatora działa z binarki zzc)"; fi
  end
fi

if [ "$INIT" = "zenitd" ]; then
  say "z# (budowa zenitd): wrapper z Z-Sharp kompilowany zzc"
  zzc /opt/Z-Sharp/wrapper/main.zsharp -o /usr/local/bin/z#
  end
fi

say "zlb (${ZLB_SOURCE})"
if [ "$ZLB_SOURCE" = "release" ]; then
  # zlb: BEZ zastępstwa starym wydaniem — zlb 0.1.0 (v0.0.1) odrzuca manifest tej dystrybucji (distro.base itd.)
  ZS_FALLBACK_VERSION= bash "$CI/fetch-tool.sh" "$ORG" zlb /usr/local/bin "${ZLB_VERSION:-}" \
    || { echo "::error::brak wydania zlb dla wersji z Z#.toml. Opublikuj wydanie zlb, podaj zlb_version istniejącego wydania albo wybierz zlb_source=source." >&2; exit 1; }
else
  rm -rf /opt/zlb-src
  git clone --depth 1 --branch "${ZLB_REF:-main}" "https://github.com/${ORG}/zlb.git" /opt/zlb-src
  zzc /opt/zlb-src/src/main.zsharp -o /usr/local/bin/zlb
fi
zlb version
end

SETS=(
  --set "distro.base=${BASE}"
  --set "init.system=${INIT}"
  --set "installer.mode=${INSTALLER_MODE}"
  --set "installer.compile=yes"
  --set "atomic.enabled=${ATOMIC}"
  --set "zsi.binary_dir=/opt/ztools"
  --set "zsi.tools=${TOOLS}"
  --set "zsi.core=path"
  --set "zsi.core_path=/opt/Z-Sharp"
)
[ "$BASE" = "leap" ] && SETS+=(--set "distro.base_version=${LEAP_VERSION}")
[ "$INSTALLER_MODE" = "live-desktop" ] && SETS+=(--set "desktop.id=${DESKTOP}")
[ -n "${ZENIT_VERSION:-}" ] && SETS+=(--set "distro.version=${ZENIT_VERSION}")
if [ "$ATOMIC" = "true" ]; then SETS+=(--set "atomic.require_secret=true"); fi
VERSION="$(awk -F'"' '/^version[[:space:]]*=/{print $2; exit}' zlb.toml)"
[ -n "${ZENIT_VERSION:-}" ] && VERSION="$ZENIT_VERSION"
SUFFIX="$BASE"; [ "$BASE" = "leap" ] && SUFFIX="leap-${LEAP_VERSION}"
LAYOUT="$INSTALLER_MODE"; [ "$INSTALLER_MODE" = "live-desktop" ] && LAYOUT="live-${DESKTOP}"
KIND="normal"; [ "$ATOMIC" = "true" ] && KIND="atomic"
SETS+=(--set "build.iso_name=zenit-${VERSION}-${SUFFIX}-${INIT}-${KIND}-${LAYOUT}-x86_64.iso")

say "zlb check"
export ZLB_ATOMIC_SECRET="${ZLB_ATOMIC_SECRET:-}"
zlb check -C /work "${SETS[@]}"
end

say "zlb build"
zlb build -C /work "${SETS[@]}" -v
end

say "zlb verify"
zlb verify -C /work "${SETS[@]}" || echo "::warning::zlb verify zgłosiło uwagi"
end
ls -la /work/out
