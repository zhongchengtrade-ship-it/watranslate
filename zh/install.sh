#!/bin/sh
# Watusi 中文语言包安装脚本
set -e

BASE="https://raw.githubusercontent.com/zhongchengtrade-ship-it/watranslate/main/zh"
TMP="/tmp/watusi_zh"
DL="/Library/MobileSubstrate/DynamicLibraries"
RS="/Library/Application Support/Watusi/Resources.bundle/zh-Hans.lproj"
CC="/Library/ControlCenter/Bundles/WatusiToggle.bundle/zh-Hans.lproj"

echo "==> 下载文件"
mkdir -p "$TMP"
for f in WatusiZhHans.dylib WatusiZhHans.plist strings_main.plist strings_cc.plist; do
    echo "    $f"
    curl -sL "$BASE/$f" -o "$TMP/$f" || { echo "下载失败: $f"; exit 1; }
done
ls -la "$TMP"

echo "==> 创建目录"
mkdir -p "$DL" "$RS" "$CC"

echo "==> 安装 dylib + plist"
cp -f "$TMP/WatusiZhHans.dylib" "$DL/"
cp -f "$TMP/WatusiZhHans.plist" "$DL/"
chmod 755 "$DL/WatusiZhHans.dylib"
chmod 644 "$DL/WatusiZhHans.plist"

echo "==> 安装语言包"
cp -f "$TMP/strings_main.plist" "$RS/Localizable.strings"
cp -f "$TMP/strings_cc.plist" "$CC/Localizable.strings"
chmod 644 "$RS/Localizable.strings" "$CC/Localizable.strings"

echo ""
echo "==> 安装结果"
ls -la "$DL" | grep -i hans || echo "  !! dylib 未找到"
ls -la "$RS" || true
ls -la "$CC" || true

echo ""
echo "==> 完成，杀掉 WhatsApp 重开"
