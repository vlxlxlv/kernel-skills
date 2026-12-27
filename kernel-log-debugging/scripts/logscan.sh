#!/bin/bash
# logscan.sh <log folder>: a first look at the logs of an Android phone.
# Reads logcat, dmesg, getprop and an unpacked bug report. Prints counts, so
# that a loop or a repeated crash stands out. It does not explain anything.
D=$1; [ -d "$D" ] || { echo "usage: logscan.sh <folder>" >&2; exit 1; }
mapfile -d '' F < <(find "$D" -type f \( -iname '*logcat*' -o -iname '*dmesg*' -o -iname 'bugreport*.txt' -o -iname '*ramoops*' -o -iname '*kmsg*' \) -size +0 -print0)
[ ${#F[@]} -gt 0 ] || { echo "no logs in $D"; exit 1; }
g() { grep -ahE "$@" "${F[@]}" 2>/dev/null; }
# Numbers and addresses differ between two copies of the same message
norm() { sed -E 's/^(<[0-9]+>)?\[ *[0-9.]+\](\[[^]]*\])? *//; s/^[0-9-]+ [0-9:.]+ +([a-z0-9_]+ +)?[0-9]+ +[0-9]+ //; s/0x[0-9a-fA-F]+|[0-9]+/N/g' | cut -c1-170; }
top() { norm | sort | uniq -c | sort -rn | head -"$1"; }
h() { echo; echo "=== $1"; }
h "files (an empty or tiny file means that a step of the collection failed)"
find "$D" -maxdepth 3 -type f -not -path '*/lshal-debug/*' -not -path '*/FS/*' -printf '%10s %P\n' | sort -k2 | head -40
h "kernel builds seen (is it the build you think it is?)"
{ g -o 'Linux version [^ ]+'; find "$D" -name 'kernel*.txt' -exec cat {} + 2>/dev/null | grep -aoE '[0-9]+\.[0-9]+\.[0-9]+-[^ ]+'; } | sort | uniq -c
h "ROM and boot"
find "$D" -name '*getprop*' -exec grep -ahE '^\[(ro.build.(fingerprint|version.release|display.id)|ro.boot.(bootreason|slot_suffix)|sys.boot.reason|sys.boot_completed|gsm.sim.state|init.svc.zygote)\]' {} +
h "kernel faults"
g 'cut here|Unable to handle|Internal error|Kernel panic|WARNING: (CPU|C)|\bBUG: |hung_task|soft lockup|Out of memory: Kill' | top 15
h "system_server or zygote died (Android restarts, the kernel does not)"
g 'FATAL EXCEPTION IN SYSTEM PROCESS|WATCHDOG KILLING SYSTEM|Service .zygote.*(exited|received signal)|DeadSystemException' | top 10
h "crashes"
g 'FATAL EXCEPTION|Fatal signal|name: .*>>> .* <<<|Abort message' | top 20
h "loops: the most frequent messages"
for f in "${F[@]}"; do case ${f,,} in *logcat*|*bugreport*) grep -aE '^[0-9]{2}-[0-9]{2} ' "$f";; esac; done | top 12
h "busiest processes (from a bug report)"
g '^ *[0-9.]+% [0-9]+/[^:]+: [0-9.]+% user' | sort -rn | head -8
h "SELinux denials"
g 'avc: +denied' | grep -aoE 'denied +\{[^}]*\}|comm="[^"]*"|scontext=[^ ]*|tcontext=[^ ]*|tclass=[^ ]*' | awk '/^denied/{if(l)print l; l=$0; next}{l=l" "$0}END{print l}' | sed -E 's/:c[0-9,c]+//g' | sort | uniq -c | sort -rn | head -12
h "missing kernel files"
g '/(sys|proc|dev|config)/[^ :"]+.*(No such file|ENOENT|not found|Permission denied|EACCES)|(No such file|ENOENT).*/(sys|proc|dev|config)/' | grep -aoE '/(sys|proc|dev|config)/[A-Za-z0-9_./@:-]+' | sed -E 's/[:.]$//; s#/[0-9]+#/N#g' | sort | uniq -c | sort -rn | head -20
h "drivers that failed or wait"
g 'probe.*(fail|error)|deferred probe pending|firmware load for .* failed|failed with error -[0-9]+' | top 15
