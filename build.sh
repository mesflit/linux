#!/bin/bash
# Usage: build.sh version | build.sh build OUT
# Runs as root in a debian:trixie container (see .github/workflows/kernel.yml).
#   version  prints which kernel would be built, as shell variables
#   build    builds it into OUT: linux-image, linux-headers and the -mesale meta packages
# The kernel is Debian's from trixie-backports, the one Mesale OS runs: Debian's patched
# source and Debian's configuration, with config/mesale.config on top.
# Optional environment: KERNEL_SIGNING_KEY and KERNEL_SIGNING_CERT (PEM) sign the kernel
# for Secure Boot; users enroll the certificate with MOK.
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
RECIPE=$(cat "$HERE/RECIPE")
export DEBIAN_FRONTEND=noninteractive

setup_apt() {
  cat >/etc/apt/sources.list.d/backports.sources <<'EOF'
Types: deb deb-src
URIs: http://deb.debian.org/debian
Suites: trixie-backports
Components: main
Signed-By: /usr/share/keyrings/debian-archive-keyring.gpg
EOF
  apt-get -q update >/dev/null
}

# Debian's newest kernel: linux-image-amd64 depends on exactly one image package.
detect() {
  local line
  line=$(apt-cache show --no-all-versions -t trixie-backports linux-image-amd64 |
    sed -n 's/^Depends: .*\(linux-image-[^ ,]*-amd64\) (= \([^)]*\)).*/\1 \2/p')
  [ -n "$line" ] || { echo "Cannot find Debian's kernel in trixie-backports." >&2; exit 1; }
  DEBKREL=${line%% *}
  DEBKREL=${DEBKREL#linux-image-}
  DEBVER=${line#* }
  KREL=${DEBKREL%-amd64}-mesale # sorts after -amd64, so GRUB boots it by default
  VERSION=$DEBVER+mesale$RECIPE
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
 Debian's $DEBKREL kernel ($DEBVER) with Android binderfs built in,
 for Droidloom. Built by github.com/mesflit/linux.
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
    rustc rust-src bindgen \
    ca-certificates sbsigntool >/dev/null
  echo "Building $KREL ($VERSION) from Debian $DEBKREL ($DEBVER)"

  cd "$WORK"
  apt-get -q source --only-source "linux=$DEBVER" >/dev/null
  src=$(find "$WORK" -maxdepth 1 -type d -name 'linux-*' | head -1)
  apt-get -q download "linux-headers-$DEBKREL" >/dev/null
  dpkg-deb -x linux-headers-"$DEBKREL"_*.deb headers
  # The upstream packaging writes its own debian/; Debian's patches are already applied.
  mv "$src/debian" "$WORK/debian-packaging"

  cd "$src"
  base=$(make -s kernelversion)
  [[ $KREL == "$base"* ]] || { echo "Kernel $base does not match $KREL." >&2; exit 1; }
  cp "$WORK/headers/usr/src/linux-headers-$DEBKREL/.config" .config
  { cat "$HERE/config/mesale.config"; echo "CONFIG_LOCALVERSION=\"${KREL#"$base"}\""; } >"$WORK/mesale.config"
  scripts/kconfig/merge_config.sh -m .config "$WORK/mesale.config" >/dev/null
  make -s olddefconfig
  for want in CONFIG_ANDROID_BINDER_IPC=y CONFIG_ANDROID_BINDERFS=y; do
    grep -qx "$want" .config || { echo "$want did not stick." >&2; exit 1; }
  done
  [ "$(make -s kernelrelease)" = "$KREL" ] || { echo "Release is $(make -s kernelrelease), not $KREL." >&2; exit 1; }
  cp .config "$OUT/config-$KREL"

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
  meta linux-image-mesale "linux-image-$KREL" "Mesale OS kernel with Android binderfs"
  meta linux-headers-mesale "linux-headers-$KREL" "Headers for the Mesale OS kernel, for DKMS drivers"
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
