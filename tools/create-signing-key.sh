#!/bin/sh
# Usage: tools/create-signing-key.sh
# Creates the Secure Boot signing key once, for the maintainer. Put the two files in the
# repository secrets KERNEL_SIGNING_KEY and KERNEL_SIGNING_CERT, then delete them.
# Replacing the key later means every user enrolls the new certificate again.
set -eu
dir=$(mktemp -d)
openssl req -new -x509 -newkey rsa:4096 -nodes -sha256 -days 36500 \
  -subj "/CN=Mesale OS kernel signing/" \
  -addext "extendedKeyUsage=codeSigning" \
  -keyout "$dir/KERNEL_SIGNING_KEY.pem" -out "$dir/KERNEL_SIGNING_CERT.pem" 2>/dev/null
echo "Created in $dir:"
ls "$dir"
echo "gh secret set KERNEL_SIGNING_KEY -R mesflit/linux <$dir/KERNEL_SIGNING_KEY.pem"
echo "gh secret set KERNEL_SIGNING_CERT -R mesflit/linux <$dir/KERNEL_SIGNING_CERT.pem"
