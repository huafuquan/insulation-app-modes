#!/bin/sh
# Package-external, fixed helper only. No root scan, saved random root, or save operation.
set -u
report=$(mktemp /tmp/insulation-startup6-helper.XXXXXX) || exit 1
rc=78
{
 date
 id
 if [ "$(id -u)" != 0 ]; then
  echo '请在越狱 root 终端运行；未执行 helper。'; rc=77
 else
  helper=''
  # In the RootHide bootstrap namespace /var/jb may resolve to /.
  # These are fixed aliases of the installed tool, not a scan of randomized roots.
  for candidate in /usr/libexec/insulation-startup-save /var/jb/usr/libexec/insulation-startup-save; do
   if [ -x "$candidate" ]; then helper=$candidate; break; fi
  done
  if [ -z "$helper" ]; then
   echo '当前命名空间未发现已安装的 startup-save；正式版不含此工具。未运行旧随机根、未执行保存。'
  else
   printf 'fixed installed helper alias=%s\n' "$helper"
   "$helper" --diagnose
   rc=$?
   printf 'helper exit=%s\n' "$rc"
  fi
 fi
} >"$report" 2>&1
cat "$report"
printf '\nReport retained: %s\n' "$report"
exit "$rc"
