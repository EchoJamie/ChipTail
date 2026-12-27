#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

format=${1:-dmg}
case "$format" in
    dmg|zip|package) ;;
    *) echo "用法：$0 [dmg|zip|package]" >&2; exit 2 ;;
esac

# 同一目录只允许一个打包任务。临时文件与成品同卷，全部成功后再替换。
work="dist/.packaging"
mkdir -p dist
if ! mkdir "$work"; then
    echo "无法创建打包目录，请检查是否已有任务在运行。" >&2
    exit 1
fi
trap 'rm -rf -- "$work"' EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
mkdir "$work/tools"
export TMPDIR="$PWD/$work/tools/"

stage="$work/volume"
MAKEFLAGS= make -j2 release-universal APP_DIR="$stage"
name=$(plutil -extract CFBundleName raw Info.plist)
app="$stage/$name.app"
version=$(plutil -extract CFBundleShortVersionString raw "$app/Contents/Info.plist")
executable=$(plutil -extract CFBundleExecutable raw "$app/Contents/Info.plist")
archs=$(lipo -archs "$app/Contents/MacOS/$executable")
base="$name-$version-macOS-universal"
outputs=()

if [[ "$format" != zip ]]; then
    ln -s /Applications "$stage/Applications"
    hdiutil create -quiet -volname "$name" -srcfolder "$stage" -format UDZO "$work/$base.dmg"
    outputs+=("$base.dmg")
fi
if [[ "$format" != dmg ]]; then
    ditto -c -k --sequesterRsrc --keepParent "$app" "$work/$base.zip"
    outputs+=("$base.zip")
fi

for file in "${outputs[@]}"; do
    if [[ -e "dist/$file" ]] && lsof -t "dist/$file" >/dev/null; then
        echo "文件仍在使用，请先卸载或关闭 dist/$file" >&2
        exit 1
    fi
done
for file in "${outputs[@]}"; do
    mv "$work/$file" dist/
    echo "已生成 dist/$file"
done
printf '%s %s · Release · %s · Apple Development 签名，未公证\n' "$name" "$version" "$archs"
