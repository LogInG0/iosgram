#!/bin/bash
set -euo pipefail
umask 077
input=$1
output=$2
: "${IPA_PASSWORD:?Missing IPA_PASSWORD}"
python3 - "$input" <<'PY'
import plistlib, sys, zipfile
with zipfile.ZipFile(sys.argv[1]) as archive:
    assert archive.testzip() is None, "corrupt archive"
    plist = plistlib.loads(archive.read("Payload/Telegram.app/Info.plist"))
    executable = "Payload/Telegram.app/" + plist["CFBundleExecutable"]
    assert archive.getinfo(executable).file_size > 0, "missing executable"
    assert plist["CFBundleDisplayName"] == "iosgram", "unexpected application"
PY
printf '%s\n' "$IPA_PASSWORD" | gpg --batch --pinentry-mode loopback --passphrase-fd 0 \
    --symmetric --cipher-algo AES256 --output "$output" "$input"
