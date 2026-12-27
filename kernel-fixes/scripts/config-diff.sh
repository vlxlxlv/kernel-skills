#!/bin/bash
# config-diff.sh <stock config> <new .config>: options that the stock kernel has
# and the new one does not, vendor options first. Get the stock config with
# scripts/extract-ikconfig from the stock Image.
[ -f "$1" ] && [ -f "$2" ] || { echo "usage: config-diff.sh <stock config> <new .config>" >&2; exit 1; }
V='TRAN|MTK|MEDIATEK|SCHED_TUNE|SDCARD|ION|ASHMEM|FPSGO|CCCI|CUSTOM|NVT|PANEL|FLASH|CHARG'
join -t= -a1 -e missing -o 0,1.2,2.2 <(grep '^CONFIG_' "$1" | sed 's/=/=/' | sort -t= -k1,1) <(grep '^CONFIG_' "$2" | sort -t= -k1,1) |
  awk -F= -v v="$V" '$2!=$3 {l=sprintf("%-46s stock %-18s new %s",$1,$2,$3); if($1 ~ v)a[++n]=l; else b[++m]=l}
  END{print "== vendor and Android (" n+0 ")"; for(i=1;i<=n;i++)print a[i]; print "\n== others (" m+0 ")"; for(i=1;i<=m;i++)print b[i]}'
