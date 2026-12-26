#!/bin/bash
set -euo pipefail

# 在 macOS 上本地生成巨魔商店可安装的 IPA
# 用法: bash build.sh

cd "$(dirname "$0")"

echo "[1/5] 检查工具..."
command -v xcodegen >/dev/null || { echo "缺少 xcodegen: brew install xcodegen"; exit 1; }
command -v ldid    >/dev/null || { echo "缺少 ldid: brew install ldid"; exit 1; }

echo "[2/5] 生成 Xcode 工程..."
xcodegen generate

echo "[3/5] 编译 (arm64, 不签名)..."
xcodebuild -project FloatingMini.xcodeproj \
  -scheme FloatingMini \
  -configuration Release \
  -sdk iphoneos \
  -arch arm64 \
  -derivedDataPath build \
  CODE_SIGNING_ALLOWED=NO \
  CODE_SIGNING_REQUIRED=NO \
  build

APP="build/Build/Products/Release-iphoneos/FloatingMini.app"

echo "[4/5] ldid 假签名..."
ldid -Sentitlements.plist "$APP/FloatingMini"

echo "[5/5] 打包 IPA..."
rm -rf Payload FloatingMini-TrollStore.ipa
mkdir -p Payload
cp -R "$APP" Payload/
zip -qry FloatingMini-TrollStore.ipa Payload

echo "完成: $(pwd)/FloatingMini-TrollStore.ipa"
