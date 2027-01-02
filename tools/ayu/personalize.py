"""Personalize an iosgram offline template before Apple signing. Run on a trusted local computer."""
import argparse
import getpass
import os
from pathlib import Path
import plistlib
import re
import zipfile

APP = "Payload/Telegram.app/"


def has_template_marker(ipa, executable):
    # BuildConfig is a TelegramUI dependency. Bazel can link it into the
    # framework instead of the launcher. Do not accept an arbitrary resource.
    marker = b"iosgram.plist"
    for binary in (executable, "Frameworks/TelegramUIFramework.framework/TelegramUIFramework"):
        if APP + binary not in ipa.namelist():
            continue
        with ipa.open(APP + binary) as stream:
            tail = b""
            while block := stream.read(1024 * 1024):
                chunk = tail + block
                if marker in chunk:
                    return True
                tail = chunk[-(len(marker) - 1):]
    return False


def personalize(source, destination=None, app_id="", app_hash="", model=None, bottle=None):
    with zipfile.ZipFile(source) as ipa:
        info = plistlib.loads(ipa.read(APP + "Info.plist"))
        executable = info["CFBundleExecutable"]
        if (info.get("CFBundleDisplayName") != "iosgram"
                or not ipa.getinfo(APP + executable).file_size
                or not has_template_marker(ipa, executable)):
            raise ValueError("Expected the iosgram offline template")
        if ipa.testzip() or APP + "iosgram.plist" in ipa.namelist():
            raise ValueError("Corrupt or already personalized template")
        if not destination:
            return
        if not re.fullmatch(r"[1-9][0-9]{0,9}", app_id) or int(app_id) > 2147483647:
            raise ValueError("Invalid Telegram API ID")
        if not re.fullmatch(r"[0-9a-fA-F]{32}", app_hash):
            raise ValueError("Invalid Telegram API hash")
        if model and (model.stat().st_size > 64 * 1024 * 1024 or not zipfile.is_zipfile(model)):
            raise ValueError("Expected a USDZ file up to 64 MB")
        prop = APP + "Vesper-Rum.usdz"
        if bottle:
            if prop not in ipa.namelist():
                raise ValueError("This template has no replaceable bottle resource")
            if bottle.stat().st_size > 8 * 1024 * 1024 or not zipfile.is_zipfile(bottle):
                raise ValueError("Expected a bottle USDZ up to 8 MB")
            with zipfile.ZipFile(bottle) as scene:
                if not scene.namelist() or not scene.namelist()[0].endswith((".usdc", ".usd", ".usda")) or scene.testzip():
                    raise ValueError("Invalid USDZ scene")
        os.umask(0o077)
        with zipfile.ZipFile(destination, "x") as output:
            for member in ipa.infolist():
                if bottle and member.filename == prop:
                    output.write(bottle, prop)
                else:
                    output.writestr(member, ipa.read(member))
            output.writestr(APP + "iosgram.plist", plistlib.dumps(
                dict(apiId=int(app_id), apiHash=app_hash), fmt=plistlib.FMT_BINARY))
            if model:
                output.write(model, APP + "Femme-Soule-iosgram.usdz")

if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("template", type=Path)
    parser.add_argument("--output", type=Path, default=Path("iosgram.ipa"))
    parser.add_argument("--model", type=Path)
    parser.add_argument("--bottle", type=Path, help="Local open bottle USDZ with its lip at the top")
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    if args.check:
        personalize(args.template)
    else:
        personalize(args.template, args.output, getpass.getpass("Telegram API ID: ").strip(),
                    getpass.getpass("Telegram API hash: ").strip(), args.model, args.bottle)
        print("Private archive created. Re-sign the app and its extensions before installing.")
