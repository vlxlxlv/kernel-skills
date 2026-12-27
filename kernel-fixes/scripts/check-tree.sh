#!/bin/bash
# check-tree.sh [-o build dir] <kernel tree> [directory ...]: which recipes apply?
# Looks for old interfaces and known mistakes in vendor code. A hit is a place to
# look at, not a proven bug. Without directories the usual vendor ones are used.
# With -o only C files count that have an object file. Vendor trees are full of
# drivers for other chips, so use it as soon as there is a build.
OUT=; [ "$1" != -o ] || { OUT=$(realpath "$2"); shift 2; }
T=$1; [ -f "$T/Makefile" ] && [ -d "$T/drivers" ] || { echo "usage: check-tree.sh [-o build dir] <kernel tree> [directory ...]" >&2; exit 1; }
cd "$T"; shift; D=("$@")
[ ${#D[@]} -gt 0 ] || for d in drivers/misc/mediatek drivers/gpu/mediatek drivers/gpu/drm/mediatek drivers/gpu/drm/panel drivers/media/platform/mtk-vcodec \
  drivers/power/supply/mediatek drivers/input/touchscreen drivers/input/fingerprint drivers/input/keyboard/mediatek drivers/tee/gud drivers/leds drivers/soc/mediatek \
  drivers/clk/mediatek drivers/iommu sound/soc/mediatek sound/soc/codecs/fs18xx drivers/staging/android; do [ -d "$d" ] && D+=("$d"); done
awk '/^VERSION|^PATCHLEVEL/{printf "%s%s",s,$3; s="."}END{print " tree"}' Makefile
built() {
  if [ -z "$OUT" ]; then cat; else while IFS= read -r l; do f=${l%%:*}; case $f in *.c) [ -e "$OUT/${f%.c}.o" ] || continue;; esac; printf '%s\n' "$l"; done; fi; }
n=0
# id, file pattern, extended regular expression
while IFS=$'\t' read -r id inc re; do
  [ -n "$id" ] || continue
  hits=$(grep -rnE --include="$inc" -- "$re" "${D[@]}" 2>/dev/null | grep -vE '^[^:]+:[0-9]+:[[:space:]]*(/[*/]|[*]|#[^d])' | built); [ -n "$hits" ] || continue
  n=$((n + 1)); printf '%-22s %4d places  e.g. %s\n' "$id" "$(wc -l <<< "$hits")" "$(head -1 <<< "$hits" | cut -c1-110 | tr '\t' ' ')"
done <<'P'
kbuild-quotes	Makefile	\$\(CONFIG_[A-Z0-9_]+\) *, *"
kbuild-src	Makefile	\$\(srctree\)/\$\(src\)
kbuild-extra-cflags	Makefile	EXTRA_CFLAGS
kbuild-werror	Makefile	(cc|EXTRA_C|subdir-cc)flags.*-Werror
fb-notifier	*.c	fb_register_client|FB_EVENT_BLANK|FB_EARLY_EVENT_BLANK
drm-unlocked	*.c	DRM_UNLOCKED
drm-prime-panel	*.c	MIPI_DSI_MODE_EOT_PACKET
seg-size	*.c	(if *\(|=) *dma_set_max_seg_size
v4l2-fh	*.c	v4l2_fh_(add|del)\([^,()]*(\([^()]*\))?[^,()]*\);
vb2-buffers	*.c	(queue|vq|q)(->|\.)num_buffers
vm-flags	*.c	(vma|vm_area)->vm_flags *(\||&)?= 
zero-length-array	*.h	^[[:space:]]+(unsigned char|char|u8|__u8|uint8_t)[[:space:]]+[a-z_]+\[0\];
sysctl-sentinel	*.c	^static struct ctl_table
remove-int	*.c	static int [a-z0-9_]*(remove|_rmv)\(struct (platform_device|i2c_client|spi_device)
class-create	*.c	class_create\(THIS_MODULE
thermal-bind	*.c	\bthermal_zone_(un)?bind_cooling_device
iommu-ops	*.c	\.domain_alloc *=|\.pgsize_bitmap *=
netdev-dummy	*.c	init_dummy_netdev|dev_base_lock
napi-list	*.c	napi(->|\.)rx_list
hci-type	*.c	hdev->dev_type
cpufreq-attr	*.c	^	*&cpufreq_freq_attr_scaling_available_freqs
follow-pfn	*.c	[^_]follow_pfn\(
property-u32	*.c	of_property_for_each_u32\([^;{]*,[^;{]*,[^;{]*,[^;{]*,
gpio-named	*.c	of_gpio_named_count
pinctrl-output	*.c	PIN_CONFIG_OUTPUT[^_]
virtqueue-names	*.c	vq_callback_t \*\*?callbacks|vq_names
class-device	*.[ch]	struct class_device
wakeup-remove	*.c	wakeup_source_remove
old-time	*.c	do_gettimeofday|getnstimeofday|struct timeval
set-fs	*.c	set_fs\(|get_fs\(
compat-alloc	*.c	compat_alloc_user_space
bug-on	*.c	^[[:space:]]+BUG(_ON)?\(
stune-path	*.[ch]	/dev/stune|schedtune
P
[ $n -gt 0 ] && echo "$n kinds. Look the names up in references/linux-6.18.md" || echo "nothing found"
echo; echo "Interfaces of the ROM that this tree provides:"
f() { grep -qrE "$2" $3 2>/dev/null && echo "  yes  $1" || echo "  NO   $1   -> $4"; }
f "sdcardfs"            'sdcardfs'          fs/Kconfig                    "transsion.md: Android/data"
f "schedtune cgroup"    'SUBSYS\(schedtune' include/linux/cgroup_subsys.h "transsion.md: soft reboot"
f "f2fs tran_gc option" 'tran_gc'           fs/f2fs                       "transsion.md: /data does not mount"
f "torch_level file"    'DEVICE_ATTR.*torch_level' drivers/misc                      "transsion.md: camera service crashes"
[ -e drivers/staging/android/ashmem.c ] || [ -e drivers/staging/android/ashmem-legacy.c ] && echo "  yes  ashmem in C" || echo "  NO   ashmem in C   -> linux-6.18.md: Android parts"
