#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../.."
mode=${1:-all}
case "$mode" in
  all|logic|ios) ;;
  *) echo "Usage: $0 [all|logic|ios]" >&2; exit 2 ;;
esac
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
if [[ "$mode" != ios ]]; then
  swiftc submodules/TelegramCore/Sources/Ayu/AyuOptions.swift \
    submodules/AyuKit/Sources/{AssistantClient,AssistantAction,RigMotion,Performance,SecondaryMotion,TableReactions}.swift \
    tools/ayu/main.swift -o "$work/check"
  "$work/check"
fi
if [[ "$mode" == ios || ( "$mode" == all && $(uname) == Darwin ) ]]; then
  if ! command -v xcrun >/dev/null; then
    echo "The iOS type check needs macOS and Xcode." >&2
    exit 1
  fi
  # Typecheck the UI against the actual iPhone SDK. Full Telegram integration is a separate build.
  ios=(xcrun --sdk iphonesimulator swiftc -target "$(uname -m)-apple-ios15.0-simulator" -sdk "$(xcrun --sdk iphonesimulator --show-sdk-path)")
  "${ios[@]}" -emit-module -module-name TelegramCore submodules/TelegramCore/Sources/Ayu/AyuOptions.swift -emit-module-path "$work/TelegramCore.swiftmodule"
  "${ios[@]}" -I "$work" -parse-as-library -typecheck submodules/AyuKit/Sources/*.swift tools/ayu/SimulatorHost.swift submodules/TelegramUI/Sources/AyuAssistantButton.swift
fi
