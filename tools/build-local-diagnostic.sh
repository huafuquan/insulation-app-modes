#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
SDK=${SDK:-/opt/theos-sdks-src/iPhoneOS16.5.sdk}
CC=${CC:-/var/minis/workspace/insulation-ui/tools/apple_clang.py}
mkdir -p local-diagnostic-check
for arch in arm64 arm64e; do
 for source in Runtime Observer; do
  python3 "$CC" -target "$arch-apple-ios14.0" -isysroot "$SDK" -nostdinc++ -std=c++17 -fobjc-arc -fblocks -O2 -Wall -Wextra -Werror -c "addon/$source.mm" -o "local-diagnostic-check/$source.$arch.o" >"local-diagnostic-check/$source.$arch.compile.log" 2>&1
  extra=''
  if [ "$source" = Observer ]; then extra='-framework UIKit'; fi
  python3 "$CC" -target "$arch-apple-ios14.0" -isysroot "$SDK" -dynamiclib "local-diagnostic-check/$source.$arch.o" -o "local-diagnostic-check/$source.$arch.dylib" -install_name "@loader_path/InsulationAppMode$source.dylib" -framework Foundation -lobjc -lc++ $extra >"local-diagnostic-check/$source.$arch.link.log" 2>&1
 done
done
for source in Runtime Observer; do
 llvm-lipo -create "local-diagnostic-check/$source.arm64.dylib" "local-diagnostic-check/$source.arm64e.dylib" -output "local-diagnostic-check/InsulationAppMode$source.dylib"
 ldid -S -Cadhoc "local-diagnostic-check/InsulationAppMode$source.dylib"
 llvm-lipo -info "local-diagnostic-check/InsulationAppMode$source.dylib"
 sha256sum "local-diagnostic-check/InsulationAppMode$source.dylib"
done
python3 tests/test_runtime.py
python3 tests/test_policy.py
python3 tests/test_diagnostic.py
