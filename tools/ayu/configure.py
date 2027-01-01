"""Inject credentials only into an ephemeral local build configuration."""
import json
import os
from pathlib import Path
import re
import sys

def configuration(env):
    app_id = env.get("TG_API_ID", "").strip()
    app_hash = env.get("TG_API_HASH", "").strip()
    password = env.get("IPA_PASSWORD", "")
    if not re.fullmatch(r"[1-9][0-9]{0,9}", app_id) or int(app_id) > 2147483647:
        raise ValueError("Set TG_API_ID to the numeric Telegram API ID")
    if not re.fullmatch(r"[0-9a-fA-F]{32}", app_hash):
        raise ValueError("Set TG_API_HASH to the Telegram API hash")
    if len(password) < 16 or len(password.splitlines()) != 1 or password.strip() != password or password in (app_id, app_hash):
        raise ValueError("Use an independent, single-line IPA_PASSWORD with at least 16 characters")
    data = json.loads(Path("build-system/appstore-configuration.json").read_text())
    data.update(api_id=app_id, api_hash=app_hash, is_appstore_build="false", app_specific_url_scheme="iosgram")
    return data

if __name__ == "__main__":
    config = configuration(os.environ)
    os.umask(0o077)
    with open(sys.argv[1], "x") as output:
        json.dump(config, output)
