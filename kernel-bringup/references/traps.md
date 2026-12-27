# Symptoms and causes

All of these happened on one port from 4.19 to 6.18. Your names differ, the
patterns do not.

## Contents

- Early boot
- Display
- Android restarts, heat
- Storage and apps
- Radios, USB, sensors
- Video, camera, charging
- Changes of the common kernel to look for
- Build

## Early boot

| Symptom | Cause | What to do |
|---|---|---|
| Reset before the first log line | wrong load address, image too big, or device tree in the wrong format | compare header and addresses with the stock image, read the bootloader |
| NULL pointer in a power, thermal or DVFS driver | drivers call each other before the probe. The init order changed | return an error until the probe is done |
| `BUG_ON` when a power domain is switched | a check for clocks that are still on | print the registers instead of stopping the phone |
| A driver waits forever, "deferred probe pending" | the device tree names a regulator, phandle or DSP that nothing provides | look what stock provides, remove or add it |
| Every firmware request fails with -13 | a new SELinux check that the policy of the ROM does not know | compare with what Android did for old policies |

## Display

| Symptom | Cause |
|---|---|
| Kernel is alive, screen keeps the logo, no error | the ioctl of the composer has another layout. DRM accepts any size, so the driver reads zero layers and reports success |
| Backlight stays off | the PWM driver has no entry for the SoC, and the clock that the bootloader turned on is switched off as unused |
| Wrong refresh rate | DRM derives the rate from the pixel clock. The old driver stored it separately |
| Screen stays black after suspend | the reset sequence of the panel, or a touch controller inside the panel that lost its firmware |

## Android restarts, heat

| Symptom | Cause |
|---|---|
| Phone goes back to the boot animation, uptime of the kernel keeps growing | `system_server` crashed. It is not a kernel panic. Look for `FATAL EXCEPTION IN SYSTEM PROCESS` |
| "Unknown error" from `Process.getProcessGroup` | the ROM uses `/dev/stune`. Without the schedtune controller the task profile library cannot name the group |
| Two processes at 99 %, phone gets hot | an ioctl that should sleep returns at once, because its driver is turned off. The HAL calls it in a loop, and logd writes each answer |
| Modem and SIM vanish for some seconds | a result of the restart above, not a modem bug |

When you turn a vendor feature off, look at what its ioctls did. "Return 0"
is wrong for a call that waits for an event.

## Storage and apps

| Symptom | Cause |
|---|---|
| A game or app closes at the start, others work | `Android/data` is opened another way. Look for how vold mounts it: sdcardfs, FUSE BPF or a bind mount |
| "Could not open" for a file that exists | names that differ in case. sdcardfs ignores the case, f2fs without case folding does not. The `/data` partition of an old phone was formatted without it |
| `/data` does not mount | a mount option in the fstab of the vendor that the common kernel does not know |

## Radios, USB, sensors

| Symptom | Cause |
|---|---|
| WiFi, Bluetooth, GPS and FM are all dead | one common chip driver. Here its device tree node had no link to the PMIC |
| USB does not show up at all | the driver that decides about host and device mode waits for a regulator that the charger driver does not register, or the PHY keeps the data lines during charger detection |
| WiFi drops and comes back, others stay connected | the driver obeys a deauth for another address |
| WiFi missing after boot, sometimes | a module that probes before the chip driver knows its memory region |
| Fingerprint does not answer | wrong supply voltage. Check the limits against stock before anything else |
| Torch dead, camera works | the flashlight core has a list of channels per driver name |
| Camera service crashes when a camera closes | the HAL opens a sysfs file and does not check the result. The file has to exist |
| Touch dead on some units only | the list of chip IDs is shorter than the one of stock, or a generic entry matches first and selects a wrong memory map |

## Video, camera, charging

| Symptom | Cause |
|---|---|
| Hardware decoder for one format is refused | the format is listed under a new name, its frame sizes with profile and level are not |
| Night photo is black | a sysfs file with the module name of the sensor is missing, so the tuning library is not found. Check what the library does once it loads |
| Fast charging ends after minutes | the time limit of the adapter. Stock lowers the power, it does not stop |
| Rear camera works once | a power domain stays on because `sync_state()` never comes |

## Changes of the common kernel to look for

Search the vendor code for these when you go from 4.19 or 5.x to 6.x:

- `ion` is gone, DMA-BUF heaps replace it. Old vendor code needs a compat layer,
  and each caller expects a file with its own SELinux label.
- V4L2 passes no file handle to the ioctl handlers any more, and drivers have
  to use one. Both give a NULL pointer on the first call.
- `platform_driver.remove` returns nothing, `class_create()` lost an argument,
  `proc_ops` replaced `file_operations` for procfs, `register_sysctl()` checks
  the size of the table.
- Zero-length arrays at the end of a struct trip the check of `memcpy()`.
- The cpufreq core creates files that vendor drivers used to create.
- The common kernel dropped schedtune, sdcardfs and the ashmem driver.
- VFS prototypes change with every release. Read `overlayfs` of the same tree
  for the current way to stack on another filesystem.

## Build

- Kbuild passes the values of `CONFIG_` strings without quotes to newer
  Makefiles. `ifeq ($(CONFIG_X),"mt6877")` is then never true, and the driver
  is silently left out.
- `$(filter m,...)` style checks can turn a feature on that is off.
- An option can be selected by a vendor `Kconfig.default`. "is not set" in the
  defconfig is ignored then.
- Some Android options pull others in. Turn one off and compare the whole
  `.config`, not one line.
