#!/bin/sh
# Diagnostic-only, outside deb. No service control or complete enumeration.
set -u
report=$(mktemp /tmp/insulation-startup5-services.XXXXXX) || exit 1
work=$(mktemp -d /tmp/insulation-startup5-probe.XXXXXX) || exit 1
trap 'rm -f "$work/status" "$work/prefix"; rmdir "$work"' EXIT HUP INT TERM
{
 echo 'Insulation startup5 bounded service summary'
 date
 echo 'Scope: four explicitly named system-domain jobs ONLY; not all device services.'
 echo 'startup4 system service count=8 described that domain only; active count is not a full service list.'
 echo 'Each read-only print has 3-second timeout + 1-second kill grace; retained prefix <=4096 bytes.'
 echo 'Prefix cap may SIGPIPE the producer; never uses file-size ulimit/SIGXFSZ.'
 if ! command -v timeout >/dev/null 2>&1; then
  echo 'timeout unavailable: all service queries skipped; no unbounded fallback.'
 else
  launchctl=''
  for p in /bin/launchctl /usr/bin/launchctl /var/containers/Bundle/Application/.jbroot-47F14CCD1C88D675/bin/launchctl; do
   if [ -x "$p" ]; then launchctl=$p; break; fi
  done
  if [ -z "$launchctl" ]; then echo 'launchctl unavailable'; else
   printf 'launchctl=%s\n' "$launchctl"
   for label in com.apple.fseventsd com.apple.notifyd com.apple.logd_helper com.apple.xpc.roleaccountd; do
    printf '\n=== system/%s ===\n' "$label"
    rm -f "$work/status"
    (timeout -k 1 3 "$launchctl" print "system/$label" 2>&1; printf '%s\n' "$?" >"$work/status") | head -c 4096 >"$work/prefix"
    shown=0
    while IFS= read -r line || [ -n "$line" ]; do
     case "$line" in
      *'state = '*|*'pid = '*|*'path = '*|*'type = '*|*'runs = '*|*'last exit code = '*|*'Could not find service'*|*'Bad request'*|*'Operation not permitted'*|*'unknown option'*|*'illegal option'*)
       if [ "$shown" -lt 16 ]; then printf '%.256s\n' "$line"; shown=$((shown+1)); fi ;;
     esac
    done <"$work/prefix"
    [ "$shown" -gt 0 ] || echo 'No selected fields in retained prefix (not proof of absent job).'
    if [ -r "$work/status" ]; then IFS= read -r rc <"$work/status"; printf 'query exit=%s (124 timeout; 137 kill; 141 possible prefix-cap SIGPIPE)\n' "$rc"; else echo 'query status unavailable'; fi
   done
  fi
 fi
 echo 'Loaded != running; missing in system domain != missing from all domains. No state changes performed.'
} >"$report" 2>&1
cat "$report"
printf '\nReport retained: %s\n' "$report"
