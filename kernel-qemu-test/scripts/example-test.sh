#!/system/bin/sh
# Runs in the guest. Start commands with r, so that the log shows what was run
# and how it ended. Avoid the name "r" for a function: mksh has an alias for it.
export PATH=/system/bin:/bin:/sbin
# Keeps the Android linker quiet in a ramdisk without its generated config
mkdir -p /linkerconfig
printf 'dir.system = /system/bin\n[system]\nnamespace.default.search.paths = /system/lib64\n' > /linkerconfig/ld.config.txt
run() { echo "\$ $*"; "$@"; echo "  rc=$?"; }
{
	echo "kernel $(cat /proc/version | cut -c1-60)"
	run mount -t tmpfs tmpfs /mnt
	run /kt stress /mnt
	run /kt as 10000 10000 /system/bin/sh -c 'id; ls /data'
	echo ALL DONE
} 2>&1 | /kt log
