#!/bin/bash
# Usage: publish.sh DIR
# Runs as root in a debian:trixie container. Turns DIR, the .debs of one build, into a
# flat apt repository signed with the kernel archive key (APT_SIGNING_KEY), which
# Mesale OS trusts through mesale-base (/usr/share/keyrings/mesale-linux-archive.asc).
set -euo pipefail
: "${APT_SIGNING_KEY:?}"
[ $# = 1 ] || { sed -n 2p "$0"; exit 1; }
export DEBIAN_FRONTEND=noninteractive
apt-get -q update >/dev/null
apt-get -qy install --no-install-recommends apt-utils gnupg >/dev/null
cd "$1"
rm -f Packages Packages.gz Release InRelease Release.gpg
apt-ftparchive packages . >Packages
gzip -9nk Packages
apt-ftparchive release -o APT::FTPArchive::Release::Origin=Mesale \
  -o APT::FTPArchive::Release::Label="Mesale kernel" -o APT::FTPArchive::Release::Suite=stable . >Release
GNUPGHOME=$(mktemp -d)
export GNUPGHOME
gpg --batch --quiet --import <<<"$APT_SIGNING_KEY"
gpg --batch --yes --clearsign -o InRelease Release
gpg --batch --yes --armor --detach-sign -o Release.gpg Release
rm -rf "$GNUPGHOME"
