#!/bin/sh
# Outside-deb diagnostic only; no target writes or shell save execution.
set -u
report=$(mktemp /tmp/insulation-startup5-helper.XXXXXX) || exit 1
{
 date
 id
 if [ "$(id -u)" != 0 ]; then
  echo '请在越狱 root 终端运行；未执行 helper。'; rc=77
 else
  helper='/var/containers/Bundle/Application/.jbroot-47F14CCD1C88D675/usr/libexec/insulation-startup-save'
  if [ ! -x "$helper" ]; then echo "固定 helper 不可执行：$helper"; rc=78
  else
   echo '=== root terminal -> installed helper read-only diagnostic ==='
   "$helper" --diagnose
   rc=$?
   printf 'helper exit=%s\n' "$rc"
  fi
 fi
} >"$report" 2>&1
cat "$report"
printf '\nReport retained: %s\n' "$report"
exit "$rc"
