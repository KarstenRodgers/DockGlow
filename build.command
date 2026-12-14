#!/bin/zsh
set -eu
cd "${0:a:h}"
dest="${1:-$PWD/build}"
app="$dest/DockGlow.app"
dir=$(mktemp -d "$PWD/.build.XXXXXX")
trap 'rm -rf "$dir"' EXIT
mkdir -p "$dir/AppIcon.iconset" "$app/Contents/MacOS" "$app/Contents/Resources"
cp Info.plist "$app/Contents/Info.plist"
cp -R Resources/*.lproj "$app/Contents/Resources/"
xcrun swift Art/icon.swift "$dir/AppIcon.iconset"
iconutil -c icns "$dir/AppIcon.iconset" -o "$app/Contents/Resources/AppIcon.icns"
arches=($(uname -m))
if [[ "${UNIVERSAL:-0}" == 1 ]]; then
    arches=(arm64 x86_64)
fi
for arch in "${arches[@]}"; do
    xcrun swiftc -swift-version 5 -O -target "$arch-apple-macosx14.0" ./*.swift -o "$dir/DockGlow-$arch"
done
xcrun lipo -create "$dir"/DockGlow-* -output "$app/Contents/MacOS/DockGlow"
codesign -s - --force --identifier io.github.dockglow.DockGlow "$app"
codesign -v --strict "$app"
echo "$app"
