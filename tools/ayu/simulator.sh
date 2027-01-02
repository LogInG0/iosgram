#!/bin/bash
# Render the actual assistant SwiftUI screens, without signing in to Telegram or using API keys.
set -euo pipefail
cd "$(dirname "$0")/../.."
work=$(mktemp -d)
output=${1:?Specify a screenshot directory}
mkdir -p "$output"
device=""
cleanup() {
  if [[ -n "$device" ]]; then
    xcrun simctl shutdown "$device" || true
    xcrun simctl delete "$device" || true
  fi
  rm -rf "$work"
}
trap cleanup EXIT
if [[ -n "${2:-}" ]]; then
  unzip -q "$2" -d "$work"
  app="$work/Payload/Telegram.app"
  bundle=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$app/Info.plist")
  test "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleDisplayName' "$app/Info.plist")" = iosgram
else
ios=(xcrun --sdk iphonesimulator swiftc -target "$(uname -m)-apple-ios15.0-simulator" -sdk "$(xcrun --sdk iphonesimulator --show-sdk-path)")
app="$work/Panel.app"
mkdir -p "$app"
cp Telegram/Telegram-iOS/Resources/Vesper-{Rum,Shot}.usdz "$app/"
"${ios[@]}" -emit-library -static -emit-module -module-name TelegramCore \
    submodules/TelegramCore/Sources/Ayu/AyuOptions.swift \
    -emit-module-path "$work/TelegramCore.swiftmodule" -o "$work/libTelegramCore.a"
"${ios[@]}" -I "$work" -L "$work" -lTelegramCore -D IOSGRAM_CAPTURE -parse-as-library \
    submodules/AyuKit/Sources/*.swift tools/ayu/SimulatorHost.swift -o "$app/Panel"
python3 - "$app/Info.plist" <<'PY'
import plistlib,sys
with open(sys.argv[1],"wb") as file:
    plistlib.dump(dict(CFBundleIdentifier="org.fan.panelcheck",CFBundleExecutable="Panel",
        CFBundlePackageType="APPL",CFBundleName="Panel",CFBundleShortVersionString="1.0",
        NSMicrophoneUsageDescription="Dictate a question", NSSpeechRecognitionUsageDescription="Recognize a question locally",
        CFBundleVersion="1",MinimumOSVersion="15.0",UIDeviceFamily=[1],UILaunchScreen={}), file)
PY
codesign --force --sign - "$app"
fi
read -r runtime phone < <(xcrun simctl list -j | python3 -c '
import json,sys
db=json.load(sys.stdin)
platform=max((r for r in db["runtimes"] if r.get("isAvailable") and ".iOS-" in r["identifier"]),key=lambda r:tuple(map(int,r["version"].split("."))))
devices=db["devices"].get(platform["identifier"], [])
model=next((d["deviceTypeIdentifier"] for d in devices if d["isAvailable"] and "iPhone" in d["name"]),None)
if not model:
    model=next(d["identifier"] for d in platform["supportedDeviceTypes"] if "iPhone" in d["name"])
print(platform["identifier"],model)')
device=$(xcrun simctl create "Assistant verification" "$phone" "$runtime")
xcrun simctl boot "$device"
xcrun simctl bootstatus "$device" -b
xcrun simctl install "$device" "$app"
if [[ -n "${2:-}" ]]; then
  result=$(xcrun simctl launch "$device" "$bundle")
  pid=${result##* }
  sleep 10
  kill -0 "$pid"
  for theme in light dark; do
    xcrun simctl ui "$device" appearance "$theme"
    sleep 1
    kill -0 "$pid"
    xcrun simctl io "$device" screenshot "$output/iosgram-$theme.png"
    test -s "$output/iosgram-$theme.png"
  done
  exit 0
fi
xcrun swiftc tools/ayu/CheckScreen.swift -o "$work/check-screen"
# Let the first keyboard presentation settle before capturing any fixtures.
xcrun simctl launch "$device" org.fan.panelcheck --welcome
sleep 12
for theme in light dark; do
  xcrun simctl ui "$device" appearance "$theme"
  for mode in settings message entrance welcome; do
    result=$(xcrun simctl launch --terminate-running-process "$device" org.fan.panelcheck "--$mode")
    shot="$output/$mode-$theme.png"
    for attempt in {1..8}; do
      sleep 5
      kill -0 "${result##* }"
      xcrun simctl io "$device" screenshot "$shot"
      if "$work/check-screen" "$shot" "$mode"; then break; fi
      if [[ "$attempt" == 8 ]]; then echo "Empty screen: $mode-$theme"; exit 1; fi
    done
    if [[ "$mode" == entrance || "$mode" == welcome ]]; then
      data=$(xcrun simctl get_app_container "$device" org.fan.panelcheck data)
      cp "$data/Documents/viewport.json" "$output/$mode-$theme.json"
    fi
  done
done
python3 - "$output" <<'PY'
from pathlib import Path
import sys
screens = set()
for theme in ("light", "dark"):
    import json
    closed, opened = [json.loads((Path(sys.argv[1]) / f"{m}-{theme}.json").read_text()) for m in ("entrance", "welcome")]
    print("Scene before and after input focus", closed, opened)
    if max(abs(x-y) for x,y in zip(closed, opened)) > 1 or closed[3] < 1.65 * closed[2]:
        raise SystemExit("Assistant scene resized with keyboard")
    if abs(closed[5] / closed[3] - 0.80) > 0.005:
        raise SystemExit("Unexpected avatar height")
    for mode in ("entrance", "welcome", "message", "settings"):
        path = Path(sys.argv[1]) / f"{mode}-{theme}.png"
        data = path.read_bytes()
        if not data.startswith(b"\x89PNG\r\n\x1a\n") or data in screens:
            raise SystemExit(f"Invalid or duplicate screenshot: {path.name}")
        screens.add(data)
PY
