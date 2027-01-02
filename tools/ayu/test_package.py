"""Offline smoke tests using disposable input. No Telegram account or Apple tools needed."""
import json
import os
from pathlib import Path
import plistlib
import secrets
import subprocess
import tempfile
import zipfile

from configure import configuration
from personalize import APP, personalize


def check_template_layout(work):
    archive = Path(work) / "layout.zip"
    framework = "Frameworks/TelegramUIFramework.framework/TelegramUIFramework"
    for location in (framework, "Resources/Readme.txt"):
        with zipfile.ZipFile(archive, "w", compression=zipfile.ZIP_DEFLATED) as file:
            file.writestr(APP + "Info.plist", plistlib.dumps(
                dict(CFBundleDisplayName="iosgram", CFBundleExecutable="Launcher")))
            file.writestr(APP + "Launcher", b"test launcher")
            # The name crosses a read boundary in the framework.
            file.writestr(APP + location, b"x" * (1024 * 1024 - 4) + b"iosgram.plist")
        try:
            personalize(archive)
        except ValueError:
            if location == framework:
                raise
        else:
            assert location == framework, "Accepted a marker from a text resource"


def check():
    password = secrets.token_urlsafe(24)
    credentials = dict(TG_API_ID="123", TG_API_HASH=secrets.token_hex(16), IPA_PASSWORD=password)
    for name in credentials:
        try:
            configuration({**credentials, name: ""})
        except ValueError:
            continue
        raise AssertionError(name)
    with tempfile.TemporaryDirectory() as work:
        check_template_layout(work)
        env = dict(os.environ, **credentials, GNUPGHOME=work)
        config = Path(work) / "config.json"
        subprocess.run(["python3", "tools/ayu/configure.py", config], env=env, check=True)
        assert not config.stat().st_mode & 0o077
        assert password not in config.read_text()
        assert json.loads(config.read_text())["app_specific_url_scheme"] == "iosgram"
        archive = Path(work) / "fixture.zip"
        encrypted = Path(work) / "fixture.gpg"
        for name in ("Other", "iosgram"):
            with zipfile.ZipFile(archive, "w") as file:
                file.writestr("Payload/Telegram.app/Info.plist", plistlib.dumps(
                    dict(CFBundleDisplayName=name, CFBundleExecutable="Fixture")))
                file.writestr("Payload/Telegram.app/Fixture", b"test fixture, not an executable")
            result = subprocess.run(["bash", "tools/ayu/package.sh", archive, encrypted],
                                    env=env, capture_output=True)
            assert (result.returncode == 0) == (name == "iosgram"), result.stderr
        decrypted = subprocess.run(["gpg", "--batch", "--pinentry-mode", "loopback", "--passphrase-fd",
                                    "0", "--decrypt", encrypted], env=env, input=password.encode() + b"\n",
                                   check=True, capture_output=True)
        assert decrypted.stdout == archive.read_bytes()
        with zipfile.ZipFile(archive, "w") as file:
            file.writestr("Payload/Telegram.app/Info.plist", plistlib.dumps(
                dict(CFBundleDisplayName="iosgram", CFBundleExecutable="Fixture")))
            file.writestr("Payload/Telegram.app/Fixture", b"offline iosgram.plist fixture")
            file.writestr(APP + "Vesper-Rum.usdz", b"original")
        replacement = Path(work) / "local.usdz"
        with zipfile.ZipFile(replacement, "w") as prop:
            prop.writestr("model.usdc", b"local fixture")
        private = Path(work) / "with-bottle.zip"
        personalize(archive, private, credentials["TG_API_ID"], credentials["TG_API_HASH"], bottle=replacement)
        with zipfile.ZipFile(private) as file:
            assert file.namelist().count(APP + "Vesper-Rum.usdz") == 1
            assert file.read(APP + "Vesper-Rum.usdz") == replacement.read_bytes()
        result = Path(work) / "personalized.zip"
        personalize(archive, result, credentials["TG_API_ID"], credentials["TG_API_HASH"])
        with zipfile.ZipFile(result) as file:
            assert file.read(APP + "Vesper-Rum.usdz") == b"original"
            values = plistlib.loads(file.read("Payload/Telegram.app/iosgram.plist"))
            assert values == dict(apiId=123, apiHash=credentials["TG_API_HASH"])
        assert not result.stat().st_mode & 0o077
    print("PASS: credentials, display name, launcher and framework templates, GPG round trip with disposable ZIP")


if __name__ == "__main__":
    check()
