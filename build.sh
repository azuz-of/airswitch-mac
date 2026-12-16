#!/bin/zsh
set -e
cd "$(dirname "$0")"
app=build/AirSwitch.app
mkdir -p $app/Contents/MacOS
cp Info.plist $app/Contents/Info.plist
swiftc -O -swift-version 5 -target "$(uname -m)-apple-macos14.2" Sources/*.swift \
    -framework AppKit -framework IOBluetooth -framework CoreAudio \
    -o $app/Contents/MacOS/AirSwitch
codesign --force --sign - $app
echo "Built: $PWD/$app"
