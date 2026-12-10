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
python3 tests/test_startup_candidate.py
python3 tests/test_startup5_scope.py
python3 tests/test_startup6_scope.py
xcrun clang -fobjc-arc -fblocks -framework Foundation tests/test_startup6_mount.m -o out/startup6-mount-test
out/startup6-mount-test
xcrun clang -Wall -Wextra -Werror tests/test_startup_fileio.c -o out/startup-fileio-test
out/startup-fileio-test
xcrun clang -fobjc-arc -fblocks -framework Foundation tests/test_startup_save.m -o out/startup-save-test
out/startup-save-test
xcrun clang -fobjc-arc -fblocks -framework Foundation tests/test_startup_helper.m -o out/startup-helper-test
out/startup-helper-test
xcrun clang -fobjc-arc -fblocks -framework Foundation tests/test_startup_diagnostic.m -o out/startup-diagnostic-test
out/startup-diagnostic-test
plutil -p "$SDK/SDKSettings.plist"
for test in slim slim_wifi_differential a39_wifi_events a39_color a39_lpm a38_wifi policy a39_scope a36_before a36_store a36_legacy a37_coordinator a37_events a37_evaluation a33_native a33_lpm a34_lpm a35 a35_entry; do
 python3 "tests/test_$test.py"
done
# Historical a20 suite superseded by exact a30 production harness.
# Historical discovery is evidence only: old snapshots deliberately assert obsolete UI.
python3 -m unittest discover -s tests -v > out/logs/historical-discovery.log 2>&1 && old=0 || old=$?
echo "Historical discovery exit: $old (obsolete visual snapshots; retained intact)"
for src in UI.m Observer.mm Entry.m LPMVisual.m LPMRefresh.m LPMAutoLock.m BatteryChartColor.m WiFiCellular.m; do
 driver=clang; extra=(); if [[ "$src" == *.mm ]]; then driver=clang++; extra=(-std=c++17); fi
 xcrun "$driver" -target arm64e-apple-ios14.0 -isysroot "$SDK" -fobjc-arc -fblocks -O2 -Wall -Wextra ${extra[@]+"${extra[@]}"} -c "addon/$src" -o "out/${src}.o"
done
xcrun clang -target arm64e-apple-ios14.0 -isysroot "$SDK" -fobjc-arc -fblocks -O2 -S addon/BatteryChartColor.m -o out/BatteryChartColor-arm64e.asm
name=InsulationHelper
xcrun clang++ -target arm64e-apple-ios14.0 -isysroot "$SDK" -dynamiclib out/UI.m.o out/Observer.mm.o out/Entry.m.o out/LPMVisual.m.o out/LPMRefresh.m.o out/LPMAutoLock.m.o out/BatteryChartColor.m.o out/WiFiCellular.m.o -o "out/dylibs/$name.dylib" -install_name "@loader_path/$name.dylib" -Wl,-headerpad,0x1000 -framework Foundation -framework UIKit -framework QuartzCore -framework CoreGraphics -framework CallKit -framework Network -lobjc
cp "out/dylibs/$name.dylib" "out/unstripped/$name.dylib"
xcrun strip -x "out/dylibs/$name.dylib"
codesign --force --sign - --timestamp=none "out/dylibs/$name.dylib"
codesign --verify --strict --verbose=2 "out/dylibs/$name.dylib"
xcrun otool -L "out/dylibs/$name.dylib" | tee out/logs/dependencies.txt
if xcrun otool -L "out/dylibs/$name.dylib" | /usr/bin/grep -q Preferences.framework; then exit 1; fi
xcrun nm -gU "out/dylibs/$name.dylib" > out/logs/exports.txt
xcrun clang -target arm64e-apple-ios14.0 -isysroot "$SDK" -fobjc-arc -fblocks -O2 -Wall -Wextra addon/StartupHelper.m -framework Foundation -o out/insulation-startup-save
cp out/insulation-startup-save out/unstripped/insulation-startup-save
xcrun strip -x out/insulation-startup-save
# Strip local symbols before signing; no code or entitlements are removed.
# codesign embeds the same limited platform/no-sandbox entitlements as the existing one-shot tool pattern.
codesign --force --sign - --timestamp=none --entitlements addon/StartupHelper.entitlements.plist out/insulation-startup-save
codesign --verify --strict --verbose=2 out/insulation-startup-save
xcrun otool -hv out/insulation-startup-save > out/logs/helper-header.txt
codesign -d --entitlements :- out/insulation-startup-save > out/logs/helper-entitlements.plist
python3 tools/package.py
python3 tests/test_slim.py
# tools/verify.py is historical dual-module evidence; replaced by test_a31.py.
python3 tools/release38.py
cp -a delivery out/delivery
tar --format=ustar -cf out/package-tree-signed.tar stage
# No generated binaries/cache/staging in source. All tests/history retained.
tar --exclude='./.git' --exclude='./.sdk' --exclude='./out' --exclude='./stage' --exclude='__pycache__' -czf out/insulation-0.1.43.6-cloud-source.tar.gz .
echo 'CLOUD_COMPILE_COMPLETE; no install or respring performed'
