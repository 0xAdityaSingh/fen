#!/bin/sh
# Prints the SHA-1 of a local signing identity, creating it on first use, so macOS
# remembers Fen's permissions between builds. It lives in its own keychain, never leaves
# this Mac, and works only for apps run here. Adapted from Freefall (MIT, (c) 2026 Freefall contributors).
# Remove it with:
#   security delete-keychain ~/Library/Keychains/dot-signing.keychain-db
#   rm "$HOME/Library/Application Support/Dot/signing.pass"
set -eu
NAME="Dot Local Signing"
KC="$HOME/Library/Keychains/dot-signing.keychain-db"
PASS="$HOME/Library/Application Support/Dot/signing.pass"
identity() { security find-certificate -c "$NAME" -Z "$KC" | awk '/SHA-1/{print $3; exit}'; }
if [ -f "$KC" ] && [ -f "$PASS" ]; then
  security unlock-keychain -p "$(cat "$PASS")" "$KC"; identity; exit 0
fi
[ ! -f "$KC" ] || { echo "error: $KC exists without its password file; delete it to start over" >&2; exit 1; }
WORK="$(mktemp -d)"; trap 'rm -rf "$WORK"' EXIT
cat > "$WORK/c.cnf" <<C
[req]
distinguished_name=dn
x509_extensions=ext
prompt=no
[dn]
CN=$NAME
[ext]
basicConstraints=critical,CA:false
keyUsage=critical,digitalSignature
extendedKeyUsage=critical,codeSigning
C
/usr/bin/openssl req -x509 -newkey rsa:2048 -nodes -days 3650 -config "$WORK/c.cnf" -keyout "$WORK/k.pem" -out "$WORK/c.pem" 2>/dev/null
P="$(/usr/bin/openssl rand -hex 16)"
/usr/bin/openssl pkcs12 -export -inkey "$WORK/k.pem" -in "$WORK/c.pem" -name "$NAME" -out "$WORK/i.p12" -passout "pass:$P"
mkdir -p "$(dirname "$PASS")"
( umask 077; /usr/bin/openssl rand -hex 24 > "$PASS" )
K="$(cat "$PASS")"
security create-keychain -p "$K" "$KC"
security set-keychain-settings "$KC"
security unlock-keychain -p "$K" "$KC"
security import "$WORK/i.p12" -k "$KC" -P "$P" -T /usr/bin/codesign >/dev/null
security set-key-partition-list -S apple-tool:,apple: -s -k "$K" "$KC" >/dev/null
identity
