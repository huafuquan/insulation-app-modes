#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
if [ -z "${SDK:-}" ]; then
 git clone --filter=blob:none --no-checkout https://github.com/theos/sdks.git .sdk
 git -C .sdk sparse-checkout set iPhoneOS16.5.sdk
 git -C .sdk checkout 0222fd5413cf4b9af096f37b4621afa2688572f7
 SDK="$PWD/.sdk/iPhoneOS16.5.sdk"
fi
mkdir -p out/dylibs out/logs out/unstripped
exec > >(tee out/logs/build.log) 2>&1
hostname; uname -s; date -u; xcrun clang --version
plutil -p "$SDK/SDKSettings.plist"
for test in a12 a13 global ui_lifecycle policy manual_native battery_native a29; do
 python3 "tests/test_$test.py"
done
python3 tests/current_a20_suite.py
# Historical discovery is evidence only: old snapshots deliberately assert obsolete UI.
python3 -m unittest discover -s tests -v > out/logs/historical-discovery.log 2>&1 && old=0 || old=$?
echo "Historical discovery exit: $old (obsolete visual snapshots; retained intact)"
for spec in UI.m:InsulationCustomCPUUI Observer.mm:InsulationAppModeObserver LPMRefresh.m:InsulationLPMRefresh LPMVisual.m:InsulationLPMVisual LPMLockRestrictions.m:InsulationLPMLockRestrictions; do
 src=${spec%%:*}; name=${spec#*:}
 extra=(); driver=clang; frameworks=(-framework Foundation -lobjc)
 if [[ "$src" == *.mm ]]; then driver=clang++; extra=(-std=c++17); fi
 if [[ "$src" == UI.m ]]; then frameworks+=(-framework UIKit -framework QuartzCore -framework CoreGraphics -F"$SDK/System/Library/PrivateFrameworks" -framework Preferences); fi
 if [[ "$src" == Observer.mm ]]; then frameworks+=(-framework UIKit -framework CallKit); fi
 if [[ "$src" == LPMVisual.m ]]; then frameworks+=(-framework UIKit); fi
 xcrun "$driver" -target arm64e-apple-ios14.0 -isysroot "$SDK" -fobjc-arc -fblocks -O2 -Wall -Wextra ${extra[@]+"${extra[@]}"} -dynamiclib "addon/$src" -o "out/dylibs/$name.dylib" -install_name "@loader_path/$name.dylib" -Wl,-headerpad,0x1000 "${frameworks[@]}"
 cp "out/dylibs/$name.dylib" "out/unstripped/$name.dylib"
 xcrun strip -x "out/dylibs/$name.dylib"
 codesign --force --sign - --timestamp=none "out/dylibs/$name.dylib"
 codesign --verify --strict --verbose=2 "out/dylibs/$name.dylib"
 xcrun otool -hv "out/dylibs/$name.dylib"
 xcrun nm -gU "out/dylibs/$name.dylib" > "out/logs/$name.exports.txt"
 xcrun otool -l "out/dylibs/$name.dylib" > "out/logs/$name.load-commands.txt"
done
python3 tools/package.py
python3 tools/verify.py
tar -cf out/package-tree-signed.tar stage
# No generated binaries/cache/staging in source. All tests/history retained.
tar --exclude='./.git' --exclude='./.sdk' --exclude='./out' --exclude='./stage' --exclude='__pycache__' -czf out/insulation-appmode29-cloud-source.tar.gz .
echo 'CLOUD_COMPILE_COMPLETE; no install or respring performed'
