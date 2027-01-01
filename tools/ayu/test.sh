#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../.."
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
swiftc submodules/TelegramCore/Sources/Ayu/AyuOptions.swift submodules/AyuKit/Sources/AssistantClient.swift submodules/AyuKit/Sources/AssistantAction.swift submodules/AyuKit/Sources/RigMotion.swift submodules/AyuKit/Sources/Performance.swift submodules/AyuKit/Sources/SecondaryMotion.swift tools/ayu/main.swift -o "$work/check"
"$work/check"
if [[ $(uname) == Darwin ]]; then
  # Typecheck the UI against the actual iPhone SDK. Full Telegram integration is a separate build.
  ios=(xcrun --sdk iphonesimulator swiftc -target "$(uname -m)-apple-ios15.0-simulator" -sdk "$(xcrun --sdk iphonesimulator --show-sdk-path)")
  "${ios[@]}" -emit-module -module-name TelegramCore submodules/TelegramCore/Sources/Ayu/AyuOptions.swift -emit-module-path "$work/TelegramCore.swiftmodule"
  "${ios[@]}" -I "$work" -typecheck submodules/AyuKit/Sources/*.swift
fi
