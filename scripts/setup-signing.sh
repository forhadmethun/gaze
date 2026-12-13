#!/bin/bash
# Creates a self-signed code-signing identity on this Mac (no Apple account) and points
# Config/Signing.xcconfig at it. Safe to re-run. macOS asks once for your password to trust it.
set -euo pipefail

NAME="Gaze Local Signing"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
KC="$HOME/Library/Keychains/login.keychain-db"

if security find-identity -v -p codesigning | grep -q "\"$NAME\""; then
    echo "Signing identity \"$NAME\" already exists and is trusted."
elif security find-certificate -c "$NAME" "$KC" >/dev/null 2>&1; then
    echo "A \"$NAME\" certificate exists but is not trusted for code signing." >&2
    echo "Delete it in Keychain Access (login keychain, My Certificates), then re-run this script." >&2
    exit 1
else
    TMP="$(mktemp -d)"
    trap 'rm -rf "$TMP"' EXIT
    cat > "$TMP/cert.cnf" <<EOF
[req]
distinguished_name = dn
x509_extensions = ext
prompt = no
[dn]
CN = $NAME
[ext]
basicConstraints = critical,CA:false
keyUsage = critical,digitalSignature
extendedKeyUsage = critical,codeSigning
EOF
    # LibreSSL from macOS: its PKCS#12 output is what `security import` accepts.
    /usr/bin/openssl req -new -x509 -newkey rsa:2048 -nodes -days 3650 \
        -config "$TMP/cert.cnf" -keyout "$TMP/key.pem" -out "$TMP/cert.pem" 2>/dev/null
    PASS="$(uuidgen)" # throwaway: protects only the temporary .p12 file
    /usr/bin/openssl pkcs12 -export -inkey "$TMP/key.pem" -in "$TMP/cert.pem" \
        -name "$NAME" -passout "pass:$PASS" -out "$TMP/id.p12"
    security import "$TMP/id.p12" -k "$KC" -P "$PASS" -T /usr/bin/codesign >/dev/null
    echo "macOS will now ask for your password to trust \"$NAME\" for code signing."
    security add-trusted-cert -r trustRoot -p codeSign -k "$KC" "$TMP/cert.pem"
    echo "Created and trusted \"$NAME\"."
fi

cat > "$ROOT/Config/Signing.xcconfig" <<EOF
// Written by scripts/setup-signing.sh. Self-signed identity local to this Mac.
DEVELOPMENT_TEAM =
CODE_SIGN_IDENTITY = $NAME
CODE_SIGN_STYLE = Manual
EOF
echo "Config/Signing.xcconfig now signs with \"$NAME\". Next: make release"
