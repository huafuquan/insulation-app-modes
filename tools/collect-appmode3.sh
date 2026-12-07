#!/bin/sh
# Package-external, read-only collector. Run in the device's RootHide bootstrap shell.
# Usage: sh collect-appmode3.sh OUTPUT_DIR [INSTALLED_DYNAMICLIBRARIES_DIR]
set -eu
umask 077
out=${1:?Usage: collect-appmode3.sh OUTPUT_DIR [DYNAMICLIBRARIES_DIR]}
mkdir -p "$out"
case "$out" in /*) ;; *) out="$PWD/$out" ;; esac
exec 3>"$out/collector-status.txt"
echo 'appmode3 temporary diagnostics; contains paths/process state, review before sharing' >&3
dylibs=${2:-/Library/MobileSubstrate/DynamicLibraries}
# RootHide devkit's standard @loader_path/.jbroot mapping. Never enumerate random roots.
if root=$(CDPATH= cd -P "$dylibs/.jbroot" 2>/dev/null && pwd -P); then
    echo "bootstrap root resolved through $dylibs/.jbroot" >&3
    for process in thermalmonitord SpringBoard; do
        file="$root/var/mobile/Library/Logs/InsulationAppModes-appmode3-$process.log"
        if [ -r "$file" ]; then
            cp "$file" "$out/$process.log"
            echo "copied $process" >&3
        else
            echo "missing/unreadable $process: $file (check os_log file-channel status; root may be required)" >&3
        fi
    done
else
    echo 'cannot resolve addon .jbroot; supply actual installed DynamicLibraries directory as argument 2' >&3
fi
if command -v log >/dev/null 2>&1; then
    if log show --last 20m --style compact --predicate 'subsystem == "io.github.huafuquan.insulation-appmodes" OR eventMessage CONTAINS "InsulationAppModes appmode3"' >"$out/unified.log" 2>"$out/unified-error.txt"; then
        echo 'unified log collected (retention/access may still omit messages)' >&3
    else
        echo 'unified log failed; see unified-error.txt, file logs are independent' >&3
    fi
else
    echo 'log command unavailable; file logs only' >&3
fi
if command -v dpkg-query >/dev/null 2>&1; then
    dpkg-query -W com.doimty.insulation io.github.huafuquan.insulation-appmodes >"$out/packages.txt" 2>&1 || true
fi
echo "finished: $out" >&3
printf 'Collected to %s\n' "$out"
