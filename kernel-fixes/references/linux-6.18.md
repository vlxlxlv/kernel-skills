# Vendor code on Linux 6.18

What changed between the 4.19 to 6.6 vendor drivers and 6.18, and what to write
now. The names in the first column are those that `check-tree.sh` prints. State
of all entries: used in a kernel that runs on the phone, unless noted.

Not every hit needs a change. Vendor drivers keep code for old kernels behind
`LINUX_VERSION_CODE`, and some hits are only names. Look at the place before you
edit. Hits for `sysctl-sentinel`, `old-time` and `bug-on` always need a look.

## Contents

- Build system
- Drivers in general
- Display
- Media and camera
- Network, WiFi, Bluetooth
- Power, thermal, clocks, CPU
- Memory, IOMMU, buffers
- Sound
- Android parts that Google removed
- Includes

## Build system

| Check | Problem | Change |
|---|---|---|
| `kbuild-quotes` | string options reach Makefiles **without** quotes, so `ifeq ($(CONFIG_X),"mt6877")` is never true and drivers vanish silently | compare with `mt6877`. `patches/mediatek/kbuild-unquoted-strings.patch` |
| `kbuild-src` | `$(src)` already has the path of the source tree | use `$(src)` instead of `$(srctree)/$(src)`. `kbuild-src-path.patch` |
| | `MODULE_IMPORT_NS(NAME)` | the argument is a string: `MODULE_IMPORT_NS("NAME")` |
| `kbuild-extra-cflags` | `EXTRA_CFLAGS` is ignored, include paths are lost | `ccflags-y` |
| `kbuild-werror` | newer compilers warn more | drop it, use `CONFIG_WERROR` if you want it |
| | clang 24 refuses constants that do not fit their type | fix the type, do not turn the warning off. It found a table of channel numbers in `int8_t` |
| | objects collected with `find` are not found | list them in the Makefile |
| | `ifeq (..,m)` around an option also matches an option that is off | let Kconfig define the macro |

Do the first one before anything else. It hides whole drivers, and you would
look for bugs in code that is not in the kernel.

## Drivers in general

| Check | Change |
|---|---|
| `remove-int` | `remove` of platform, I2C and SPI drivers returns `void`. I2C `probe` has no `id` argument |
| `class-create` | `class_create("name")`, without the module |
| `class-device` | `struct device`, use the return value of `device_create()` |
| `property-u32` | `of_property_for_each_u32(np, "name", value)`, the iterators are inside |
| `gpio-named` | `of_count_phandle_with_args(np, name, "#gpio-cells")` |
| `pinctrl-output` | `PIN_CONFIG_LEVEL`. The `set` callback of a GPIO chip returns an error |
| `sysctl-sentinel` | no empty last entry, the table is registered by its size |
| `zero-length-array` | `data[]` instead of `data[0]`, or `memcpy()` reports a field-spanning write |
| `old-time` | `ktime_get_real_ts64()`, `timespec64` |
| `set-fs`, `compat-alloc` | gone. Copy into kernel memory, handle 32-bit callers in the ioctl itself |
| `wakeup-remove` | `wakeup_source_unregister()`. Always pass a device when you register |
| `bug-on` | replace a `BUG_ON()` for a state that the hardware can reach with a message. `clkchk-no-bug.patch` |
| | `timer_container_of()`, `timer_delete()`, `hrtimer_setup()` with the callback. Alarm callbacks return nothing |
| | `debugfs_create_str()` warns about a NULL string |
| | procfs files need `struct proc_ops` |
| | arrays of binary attributes are constant |
| | tables for `of_match_device()` need an empty last entry. `clkbuf-table-end.patch` |
| | `spi->master` is `spi->controller` |
| `virtqueue-names` | `find_vqs()` takes one array of `struct virtqueue_info` |

## Display

| Check | Change |
|---|---|
| `fb-notifier` | the framebuffer core sends no blank events. Use the notifier of the MediaTek display driver, see below. **Nothing fails**, the driver just never learns that the screen is off. `ged-display-notifier.patch` |
| `drm-unlocked` | delete the flag. The driver date is gone too. `drm-6.18-registration.patch` |
| `drm-prime-panel` | `MIPI_DSI_MODE_NO_EOT_PACKET`, same meaning |
| | a driver with its own `file_operations` needs `.fop_flags = FOP_UNSIGNED_OFFSET`, or **each open of `/dev/dri/card0` fails with -EINVAL** and the logo stays. `drm-open-flag.patch` (phone) |
| | `fb_create` gets the format information, panel functions return nothing |

The MediaTek notifier:

```c
#include "mtk_disp_notify.h"

static int my_notify(struct notifier_block *nb, unsigned long event, void *data)
{
	int *blank = data;

	if (event == MTK_DISP_EARLY_EVENT_BLANK && *blank == MTK_DISP_BLANK_POWERDOWN)
		my_suspend();
	else if (event == MTK_DISP_EVENT_BLANK && *blank == MTK_DISP_BLANK_UNBLANK)
		my_resume();
	return 0;
}
/* probe: */ mtk_disp_notifier_register("my-driver", &my_nb);
```

## Media and camera

| Check | Change |
|---|---|
| `v4l2-fh` | `v4l2_fh_add(fh, file)` and `v4l2_fh_del(fh, file)`, both set `file->private_data` |
| | ioctl handlers get **no** file handle, the argument is NULL. Look the context up in the file. The first ioctl crashes otherwise. `vcodec-context-from-file.patch` (phone) |
| | the core refuses to open a device without a V4L2 file handle. `camera-dpe-v4l2-fh.patch` |
| `vb2-buffers` | `vb2_get_num_buffers(queue)` |

## Network, WiFi, Bluetooth

| Check | Change |
|---|---|
| `netdev-dummy` | `alloc_netdev_dummy()`, a `struct net_device` must not be embedded. `wlan-dummy-netdev.patch`. Walk the devices under RCU, `dev_base_lock` is gone |
| `napi-list` | the list is in `napi->gro`, flush with `gro_flush_normal()`. RPS moved to `net/rps.h` |
| `hci-type` | delete, all controllers are primary |
| | cfg80211 calls take a `struct wireless_dev`. `wlan-cfg80211-wdev.patch`, `wlan-cfg80211-6.18.patch` |
| | `hmac_sha256()` and others exist in the kernel now. Rename those of the driver |

## Power, thermal, clocks, CPU

| Check | Change |
|---|---|
| `thermal-bind` | zones answer `.should_bind`, `bind` and `unbind` are gone, and there is one polling delay. `thermal-zone-interface.patch` is a complete example |
| `cpufreq-attr` | the core creates `scaling_available_frequencies`. A second one fails with -EEXIST, **the driver does not register and the CPU stays at the boot frequency**. `cpufreq-duplicate-attribute.patch` (phone) |
| | table helpers take the policy, `exit` returns nothing |
| | `power_supply_get_by_phandle()` is `power_supply_get_by_reference()`, the config takes a `fwnode` |
| | `iio_read_channel_processed()` refuses `IIO_VAL_INT_MULTIPLE`. `auxadc-processed.patch` (phone) |
| | genpd keeps domains on until `sync_state()`. `scpsys-sync-state.patch` (phone) |
| | PM QoS classes are gone, use the CPU latency QoS functions |
| | the OPP core passes `opp-level` on as performance state by itself |

## Memory, IOMMU, buffers

| Check | Change |
|---|---|
| `seg-size` | `dma_set_max_seg_size()` returns nothing |
| `vm-flags` | `vm_flags_set()` and `vm_flags_clear()` |
| `follow-pfn` | `follow_pfnmap_start()` and `follow_pfnmap_end()` |
| `iommu-ops` | `domain_alloc_paging`, the page sizes belong to the domain, map takes a count. `iommu-interface.patch` |
| | registering an IOMMU configures **all** devices that refer to it and stops at the first error. One bad node in the device tree turns the display off. See mediatek.md |
| | `__dma_fence_is_later()` takes the fence first, the `*_value_str` callbacks are gone |
| | f2fs checks the size of its node cache only on writes, a walk over a big tree fills the memory. `patches/common/f2fs-node-cache.patch` (phone) |
| | the core no longer caches the mapping of an attachment. `heaps-keep-mapped.patch` (phone) |
| | ION is gone, use DMA-BUF heaps. For an old vendor image see mediatek.md |

## Sound

- `dpcm_playback` and `dpcm_capture` are gone. Links have both directions, set
  `playback_only` or `capture_only` where that is wrong.
- The `pointer` callback of compressed streams fills `snd_compr_tstamp64`.
- `snd_printk()` is gone.

## Android parts that Google removed

| Part | When you need it | Fix |
|---|---|---|
| sdcardfs | the stock config has `SDCARD_FS=y` and `/data` has no case folding | `patches/common/sdcardfs-*.patch`, `CONFIG_SDCARD_FS=y`, `FUSE_BPF` off |
| schedtune | the stock config has `SCHED_TUNE=y` | `patches/common/schedtune.patch`, `CONFIG_CGROUP_SCHEDTUNE=y` |
| ashmem in C | you build without Rust | revert the Google commit "Remove C ashmem and memfd-ashmem-shim drivers". Check that a mapping cannot be larger than the region and that `mprotect()` cannot bring back forbidden rights |
| `firmware_load` check in SELinux | the ROM policy does not know the permission, all firmware fails with -13 | `patches/common/selinux-firmware-load.patch`. It makes one check weaker, so drop it when the policy knows the permission |

## Includes

Headers do not pull in others any more. Typical errors and what to add:

| Not declared | Include |
|---|---|
| `vmalloc`, `vfree` | `<linux/vmalloc.h>` |
| `platform_*` | `<linux/platform_device.h>` |
| `of_property_*`, `of_find_*` | `<linux/of.h>` |
| `of_match_device` | `<linux/of_device.h>` |
| `devm_pinctrl_get` | `<linux/pinctrl/consumer.h>` |
| `rps_*` | `<net/rps.h>` |
| `set_page_reserved`, `PageReserved` | `<linux/page-flags.h>` |
