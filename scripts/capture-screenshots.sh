#!/bin/bash
# App Store 掲載用スクリーンショットを撮り、キャプションを合成して fastlane/screenshots/ に置く。
# 使い方: scripts/capture-screenshots.sh <シミュレーターの UDID>
# 手順と落とし穴は docs/SCREENSHOTS.md。
set -euo pipefail

DEVICE="${1:?シミュレーターの UDID を指定してください（6.9インチの iPhone 17 Pro Max など）}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

# 時刻・電波・電池を揃える。UI テストは複製した端末で動くが、上書きは引き継がれる。
xcrun simctl boot "$DEVICE" 2>/dev/null || true
xcrun simctl status_bar "$DEVICE" override \
  --time 9:41 --batteryState charged --batteryLevel 100 --cellularBars 4 --wifiBars 3

capture() {
  local lang="$1" region="$2" out="$3"
  local result="$WORK/$lang.xcresult"

  xcodebuild test -quiet \
    -project "$ROOT/Liftra.xcodeproj" -scheme LiftraScreenshots \
    -destination "platform=iOS Simulator,id=$DEVICE" \
    -only-testing:LiftraUITests/ScreenshotTests \
    -testLanguage "$lang" -testRegion "$region" \
    -resultBundlePath "$result" \
    CODE_SIGNING_ALLOWED=NO

  # 添付は UUID 名で出てくるため、manifest の suggestedHumanReadableName から元の名前に戻す。
  local exported="$WORK/$lang-attachments" raw="$WORK/$lang-raw"
  mkdir -p "$raw"
  xcrun xcresulttool export attachments --path "$result" --output-path "$exported"
  for file in "$exported"/*.png; do
    local name
    # 一致が無いと grep が 1 を返し、pipefail と set -e で黙って止まるため || true で受ける。
    name=$(grep -A5 "\"$(basename "$file")\"" "$exported/manifest.json" \
      | grep -oE '[0-9]{2}-[a-z]+' | head -1 || true)
    if [ -z "$name" ]; then
      echo "名前を戻せない添付を飛ばします: $(basename "$file")" >&2
      continue
    fi
    cp "$file" "$raw/$name.png"
  done

  mkdir -p "$out"
  rm -f "$out"/*.png
  swift "$ROOT/tools/appstore/compose-screenshots.swift" "$raw" "$out" "$lang"
}

capture ja JP "$ROOT/fastlane/screenshots/ja"
capture en US "$ROOT/fastlane/screenshots/en-US"

xcrun simctl status_bar "$DEVICE" clear
