#!/bin/bash
# Usage: build.sh version | build.sh build OUT
# Runs as root in a debian:sid container (see .github/workflows/kernel.yml).
#   version  prints which kernel would be built, as shell variables
#   build    builds it into OUT: linux-image, linux-headers, the -mesale meta packages
#            and the complete source
# The base is the kernel Mesale OS runs, from Debian sid, with its patches and
# configuration; patches/<series>/ and config/mesale.config come on top.
# Optional environment: KERNEL_SIGNING_KEY and KERNEL_SIGNING_CERT (PEM) sign the kernel
# for Secure Boot; users enroll the certificate with MOK.
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
RECIPE=$(cat "$HERE/RECIPE")
export DEBIAN_FRONTEND=noninteractive

setup_apt() {
  # Replaces the image's own list, which has no deb-src.
  cat >/etc/apt/sources.list.d/debian.sources <<'EOF'
Types: deb deb-src
URIs: http://deb.debian.org/debian
Suites: sid
Components: main
Signed-By: /usr/share/keyrings/debian-archive-keyring.gpg
EOF
  apt-get -q update >/dev/null
}

# The newest base kernel: linux-image-amd64 depends on exactly one image package.
detect() {
  local line
  line=$(apt-cache show --no-all-versions linux-image-amd64 |
    sed -n 's/^Depends: .*\(linux-image-[^ ,]*-amd64\) (= \([^)]*\)).*/\1 \2/p')
  [ -n "$line" ] || { echo "Cannot find the base kernel in sid." >&2; exit 1; }
  DEBKREL=${line%% *}
  DEBKREL=${DEBKREL#linux-image-}
  DEBVER=${line#* }
  BASE=${DEBVER%%-*}
  local revision=${DEBVER#*-}
  KREL=$BASE-mesale # sorts after the base kernel's +deb14-amd64, so GRUB starts it
  # Rises with RECIPE and with every new revision of the same base kernel.
  VERSION=$BASE-$RECIPE.${revision%%[!0-9]*}
}

# The asset and file names GitHub keeps as they are.
safe() { printf '%s' "$1" | tr -c 'A-Za-z0-9._-' '-'; }

sign_image() {
  local deb=$1 root
  root=$(mktemp -d)
  dpkg-deb -R "$deb" "$root"
  sbsign --key "$WORK/sign.key" --cert "$WORK/sign.crt" --output "$root/boot/vmlinuz-$KREL" "$root/boot/vmlinuz-$KREL"
  (cd "$root" && find . -path ./DEBIAN -prune -o -type f -print0 | sort -z | xargs -0 md5sum | sed 's|  \./|  |' >DEBIAN/md5sums)
  dpkg-deb --root-owner-group -Zxz -b "$root" "$deb" >/dev/null
  rm -rf "$root"
}

# linux-image-mesale and linux-headers-mesale always point at the newest build.
meta() {
  local name=$1 target=$2 description=$3 root
  root=$WORK/meta-$name
  mkdir -p "$root/DEBIAN"
  cat >"$root/DEBIAN/control" <<EOF
Package: $name
Version: $VERSION
Architecture: amd64
Maintainer: Mesale OS <mesale@localhost>
Section: kernel
Priority: optional
Depends: $target (= $VERSION)
X-Mesale-Signed: $SIGNED
Homepage: https://github.com/mesflit/linux
Description: $description
 Linux $BASE for Mesale OS: BORE scheduler, 1000 Hz, full preemption, NTSYNC,
 BBR and Android binderfs. Built by github.com/mesflit/linux.
EOF
  if [ "$name" = linux-image-mesale ]; then
    if [ "$SIGNED" = yes ]; then
      mkdir -p "$root/usr/share/mesale-linux"
      openssl x509 -in "$WORK/sign.crt" -outform DER -out "$root/usr/share/mesale-linux/mesale-kernel.der"
    fi
    install -m755 "$HERE/config/postinst" "$root/DEBIAN/postinst"
  fi
  dpkg-deb --root-owner-group -b "$root" "$OUT/$(safe "${name}_${VERSION}_amd64.deb")" >/dev/null
}

build() {
  OUT=$(realpath -m "$1")
  WORK=$(mktemp -d "${TMPDIR:-/var/tmp}/kernel.XXXX")
  mkdir -p "$OUT"
  apt-get -qy install --no-install-recommends build-essential bc bison flex libssl-dev libelf-dev \
    libdw-dev pahole rsync kmod cpio python3 dpkg-dev fakeroot zstd xz-utils lz4 gawk openssl \
    rustc rust-src rustfmt bindgen patch debhelper gcc-x86-64-linux-gnu \
    ca-certificates sbsigntool >/dev/null
  echo "Building $KREL ($VERSION) on $DEBKREL ($DEBVER)"

  cd "$WORK"
  apt-get -q source --only-source "linux=$DEBVER" >/dev/null
  src=$(find "$WORK" -maxdepth 1 -type d -name 'linux-*' | head -1)
  apt-get -q download "linux-headers-$DEBKREL" >/dev/null
  dpkg-deb -x linux-headers-"$DEBKREL"_*.deb headers
  # The kernel's own packaging writes debian/; the base patches are already applied.
  mv "$src/debian" "$WORK/base-packaging"

  cd "$src"
  [ "$(make -s kernelversion)" = "$BASE" ] || { echo "The source is $(make -s kernelversion), not $BASE." >&2; exit 1; }
  series=${BASE%.*}
  [ -d "$HERE/patches/$series" ] || { echo "No patches for Linux $series: add them under patches/$series." >&2; exit 1; }
  for patch in "$HERE/patches/$series"/*.patch; do
    echo "Applying ${patch##*/}"
    patch -p1 -N -s --no-backup-if-mismatch <"$patch"
  done
  cp "$WORK/headers/usr/src/linux-headers-$DEBKREL/.config" .config
  { cat "$HERE/config/mesale.config"; echo 'CONFIG_LOCALVERSION="-mesale"'; } >"$WORK/mesale.config"
  scripts/kconfig/merge_config.sh -m .config "$WORK/mesale.config" >/dev/null
  make -s olddefconfig
  for want in CONFIG_ANDROID_BINDER_IPC=y CONFIG_ANDROID_BINDERFS=y CONFIG_IKCONFIG_PROC=y CONFIG_SCHED_BORE=y CONFIG_HZ=1000 CONFIG_PREEMPT=y; do
    grep -qx "$want" .config || { echo "$want did not stick." >&2; exit 1; }
  done
  grep -qx '# CONFIG_RFKILL_INPUT is not set' .config || { echo "CONFIG_RFKILL_INPUT is still set." >&2; exit 1; }
  [ "$(make -s kernelrelease)" = "$KREL" ] || { echo "Release is $(make -s kernelrelease), not $KREL." >&2; exit 1; }
  cp .config "$OUT/config-$KREL"
  # The complete source of what is built, for the GPL and for anyone who wants it.
  tar -C "$WORK" --exclude-vcs --transform "s|^${src##*/}|linux-mesale-$VERSION|" \
    -cf - "${src##*/}" | xz -T0 -6 >"$OUT/linux-mesale-$VERSION.tar.xz"

  # How the kernel names itself: uname -v, /proc/version and crash reports.
  export KBUILD_BUILD_USER=mesale KBUILD_BUILD_HOST=mesaleos DEBEMAIL=mesale@localhost DEBFULLNAME="Mesale OS" KDEB_CHANGELOG_DIST=unstable
  export DISTRIBUTION_OFFICIAL_BUILD=1 DISTRIBUTOR="Mesale OS" DISTRIBUTION_VERSION="$VERSION"
  KBUILD_BUILD_VERSION_TIMESTAMP="Mesale OS $VERSION ($(date -u +%F))"
  export KBUILD_BUILD_VERSION_TIMESTAMP
  make -j"$(nproc)" KDEB_PKGVERSION="$VERSION" KDEB_SOURCENAME=linux-mesale \
    DPKG_FLAGS=--build-profiles=pkg.linux-mesale.nokerneldbg bindeb-pkg
  cd "$WORK"

  SIGNED=no
  if [ -n "${KERNEL_SIGNING_KEY:-}" ] && [ -n "${KERNEL_SIGNING_CERT:-}" ]; then
    printf '%s\n' "$KERNEL_SIGNING_KEY" >sign.key
    printf '%s\n' "$KERNEL_SIGNING_CERT" >sign.crt
    sign_image linux-image-"$KREL"_*.deb
    SIGNED=yes
  else
    echo "Not signed for Secure Boot: KERNEL_SIGNING_KEY and KERNEL_SIGNING_CERT are not set." >&2
  fi
  for deb in linux-image-"$KREL"_*.deb linux-headers-"$KREL"_*.deb; do
    mv "$deb" "$OUT/$(safe "$deb")"
  done
  meta linux-image-mesale "linux-image-$KREL" "Mesale OS kernel"
  meta linux-headers-mesale "linux-headers-$KREL" "Mesale OS kernel headers, for DKMS drivers"
  rm -rf "$WORK"
  ls -l "$OUT"
}

setup_apt
detect
case "${1:-}" in
  version) printf 'KREL=%s\nVERSION=%s\nDEBKREL=%s\nDEBVER=%s\nTAG=%s\n' "$KREL" "$VERSION" "$DEBKREL" "$DEBVER" "$(safe "v$VERSION")" ;;
  build) [ $# = 2 ] || { sed -n 2p "$0"; exit 1; }; build "$2" ;;
  *) sed -n 2p "$0"; exit 1 ;;
esac
