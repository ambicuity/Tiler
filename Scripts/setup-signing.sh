#!/bin/zsh
# Creates a self-signed code-signing identity, "Tiler Local Signing", in your login
# keychain, so every local build carries the same signature and macOS keeps Tiler's
# Accessibility permission across rebuilds (ad-hoc builds get a new identity each time).
#
#   Scripts/setup-signing.sh      # once
#   Scripts/build-app.sh          # picks the identity up automatically
#
# The key is generated in a temporary folder that is deleted afterwards; the password
# used to import it is random and used only for the import. Remove the identity any
# time in Keychain Access (search "Tiler Local Signing").
set -euo pipefail

NAME="Tiler Local Signing"
KEYCHAIN="$HOME/Library/Keychains/login.keychain-db"

if security find-certificate -c "$NAME" "$KEYCHAIN" >/dev/null 2>&1; then
  echo "“$NAME” already exists — nothing to do."
  exit 0
fi

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
chmod 700 "$TMP"

cat > "$TMP/cert.cnf" <<EOF
[req]
distinguished_name = dn
prompt = no
x509_extensions = ext
[dn]
CN = $NAME
[ext]
basicConstraints = critical, CA:false
keyUsage = critical, digitalSignature
extendedKeyUsage = critical, codeSigning
subjectKeyIdentifier = hash
EOF

openssl req -x509 -newkey rsa:2048 -sha256 -days 3650 -nodes \
  -config "$TMP/cert.cnf" -keyout "$TMP/key.pem" -out "$TMP/cert.pem" 2>/dev/null

PASS="$(openssl rand -hex 16)"
# OpenSSL 3 needs -legacy for a PKCS#12 file the macOS keychain can read; LibreSSL
# (the system openssl) doesn't have or need it.
LEGACY=()
if openssl pkcs12 -help 2>&1 | grep -q -- "-legacy"; then LEGACY=(-legacy); fi
openssl pkcs12 -export "${LEGACY[@]}" -inkey "$TMP/key.pem" -in "$TMP/cert.pem" \
  -name "$NAME" -out "$TMP/identity.p12" -passout "pass:$PASS"

# -T lets codesign use the private key without asking every build.
security import "$TMP/identity.p12" -k "$KEYCHAIN" -P "$PASS" -T /usr/bin/codesign >/dev/null

echo "Created “$NAME” in your login keychain."
