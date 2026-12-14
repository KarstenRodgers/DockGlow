#!/bin/zsh
set -eu
cd "${0:a:h}"
ver=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' Info.plist)
mkdir -p build
staging=$(mktemp -d "$PWD/build/.staging.XXXXXX")
trap 'rm -rf "$staging"' EXIT
chmod 755 "$staging"
UNIVERSAL=1 ./build.command "$staging"
ln -s /Applications "$staging/Applications"
file="DockGlow-$ver-universal.dmg"
hdiutil create -ov -format UDZO -fs HFS+ -volname DockGlow -srcfolder "$staging" "build/$file"
cd build
hdiutil verify "$file"
shasum -a 256 "$file" > "$file.sha256"
