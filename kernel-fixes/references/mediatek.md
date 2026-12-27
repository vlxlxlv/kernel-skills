# MediaTek recipes

Found on MT6877 with a vendor image for 4.19, and on MT6789 with vendor blobs for
5.10 and drivers as modules on a GKI kernel. The drivers are shared by the whole
Dimensity 700 to 1200 generation and older Helio chips, the values are not.

## Contents

- Look here first
- Compare ioctls
- Display: logo stays, display drivers wait, backlight, black screen
- USB and ADB
- WiFi, Bluetooth, GPS, FM
- Storage and SD card
- Camera and video
- CPU and GPU frequency
- Heat and power HAL
- Charging and battery
- Sleep
- Audio
- Modem
- Shared buffers for old vendor images
- Messages at boot

## Look here first

```mermaid
flowchart TD
    A([Start]) --> B[/Input: what the user sees/]
    B --> C{Does the kernel stay alive?}
    C -- No --> D[pstore or QEMU: find the first oops]
    C -- Yes --> E{Is there a picture after the logo?}
    E -- No --> F[Display recipes]
    E -- Yes --> G{Does Android stay up?}
    G -- No --> H[Look for system_server, then transsion.md]
    G -- Yes --> I{Does one part fail?}
    I -- Yes --> J[Recipe of that part]
    I -- No --> K{Is the phone hot or slow?}
    K -- Yes --> L[Heat and power HAL]
    K -- No --> M[/Output: works, test the next ROM/]
    D --> N([End])
    F --> N
    H --> N
    J --> N
    L --> N
    M --> N
```

## Compare ioctls

The most common hidden bug. The vendor image was built against the headers of
the old kernel. The size of the struct is part of the ioctl number, so a changed
struct gives "unknown command". DRM is worse: it accepts every size.

1. List the interfaces that the vendor image uses: display, `vcu`, `vpud`, `ion`,
   camera (`isp`, `dip`, `dpe`, `cam_cal`, `imgsensor`, `ccu`), `ccci`, `ged`,
   `perf_ioctl`, `mali`.
2. Build the same object file in the old and in the new tree, with debug
   information, and compare: `pahole -C <struct> old.o` and `new.o`.
3. A difference: take the layout of the old kernel. If vendor images of two
   generations are in use, tell them apart by the size and support both.
4. Check that the field order is the same too, not only the size.

## Display

### Logo stays, no error

**Symptom.** Kernel and Android run, logs look fine, the screen never changes.

**Check, in this order:**
1. `open` of `/dev/dri/card0` fails with -EINVAL: the open flag is missing.
   `patches/mediatek/drm-open-flag.patch` (phone)
2. `struct drm_mtk_layering_info` differs from the old kernel. Newer vendor
   images have four displays, older ones three. The driver then reads zero layers.

**Do.** Accept both layouts and tell them apart by `_IOC_SIZE(cmd)`:
`drm-layering-layouts.patch` (phone). Compare the other display structs too.

### Display drivers wait forever

**Symptom.** "deferred probe pending" for the display, later a crash when a power
domain is turned off.

**Check.** `mtk-iommu ... probe ... failed with error -22` and "Can only use one
larb". On 6.x the IOMMU core configures every device that refers to it and stops
at the first error.

**Do.** Set the `pseudo_m4u` nodes that mix ports of several larbs to
`status = "disabled"` if no driver uses them. `dts-pseudo-m4u-off.patch` (phone)

### Backlight stays off

**Check.** Is your SoC in the table of `drivers/pwm/pwm-mtk-disp.c`? Is the PWM
clock "unused" in the log?

**Do.** Add the register layout from the old driver:
`patches/common/mtk-disp-pwm-mt6877.patch` as a model (phone). The LED driver has
to defer when the PWM is not there: `leds-pwm-defer.patch`.

### Crash when the backlight changes early

`disp_aal_notify_backlight_changed` with a NULL CRTC: `drm-aal-early-backlight.patch`.

### Features that react to screen off never run

Look for `FB_EVENT_BLANK` in the tree. See "Display" in linux-6.18.md.

## USB and ADB

**Symptom.** The PC sees nothing, in Android and in recovery.

**Check.**
1. `extcon-mtk-usb` waits for a `vbus-supply`. Does any driver register that
   regulator? The MT6360 v1 charger driver does not.
2. The common T-PHY driver ignores the submodes with which the charger takes the
   data lines for its detection (BC1.2), so the lines are never handed over.
3. Values for the receiver in the stock device tree that the common driver does
   not read.

**Do.** (phone, for all three)
1. Drive VBUS through the charger and drop the supply: `extcon-vbus-charger.patch`.
2. `patches/common/mtk-tphy-charger-detection.patch`
3. `tphy-receiver-tuning.patch`, with **your** values

## WiFi, Bluetooth, GPS, FM

All four hang on one chip, `conninfra`. If all are dead, look there first.

**Check.** "failed to get PMIC node" in the log. The `consys` node needs
`pmic = <&main_pmic>`.

**Do.** `dts-consys-pmic.patch` (phone). Also:
- the `connfem` node with the front-end modules has to be there
- all firmware fails with -13: SELinux, see linux-6.18.md
- "failed to open conninfra.cfg" at 3 seconds is normal, the vendor partition is
  not mounted yet
- built-in drivers are started by user space through an ioctl, not at boot

### WiFi drops by itself and connects again

**Symptom.** Rare, with a strong signal, mostly while the phone is awake. Other
devices on the same access point stay connected.

**Check.**
1. `dumpsys wifi | grep NETWORK_DISCONNECTION`: `local_gen=false reason=6` or 7.
2. The driver log shows `Rx Deauth frame ,DA[..]`. Compare that address with the
   one of the phone. The line has the level INFO, so a quiet log hides it.

**Cause.** The access point sends a deauth to a station it does not know. Its
address can have the group bit set. gen4m compares the address only for unicast
frames, takes the frame as its own and disconnects.

**Do.** Accept only the own address and broadcast, for disassoc frames as well:
`wlan-deauth-address.patch` (phone)

### Other WiFi and Bluetooth recipes

| Symptom | Do |
|---|---|
| no `wlan0`, "EMI not ready" or a zero address at probe | the module loads before WMT knows the memory region. Defer, and try again from the AXI probe: `wlan-emi-defer.patch` (phone) |
| panic under kCFI in a WMT callback | the callback takes an enum, its pointer type a `UINT32`: `wmt-cfi-callbacks.patch` (phone) |
| the driver never learns that the screen is off | an out-of-tree build has no Kconfig symbol for the display driver. Define `CONFIG_DRM_MEDIATEK_V2` for it |
| clang refuses the channel tables | channels above 127 do not fit in `int8_t`: `wlan-channel-tables.patch` (phone) |

## Storage and SD card

| Symptom | Do |
|---|---|
| SD card missing | the common driver does not know your compatible. Add a fallback, for example MT8183: `dts-sd-fallback.patch` |
| SD card found, vold ignores it | the fstab matches `/devices/platform/externdevice*`: `patches/common/mtk-sd-externdevice.patch` (build) |
| eMMC controller errors on a UFS phone | disable its node |
| no RPMB on UFS 2.x, gatekeeper fails | the descriptor has one region only and reports its size in `qLogicalBlockCount` |
| UFS supply | keep the voltage of the stock device tree |

## Camera and video

| Symptom | Do |
|---|---|
| NULL pointer in the first video ioctl | `vcodec-context-from-file.patch` (phone) |
| "Unknown cmd" without end from the video daemon | `vcu-message-layout.patch`, compare all structs in the message headers |
| WARN in `v4l2_open` for the camera | `camera-dpe-v4l2-fh.patch` |
| camera calibration is not read | request struct and maximum size per sensor, see transsion.md |
| preview ok, service dies when it closes | a sysfs file, see transsion.md |

### The HEVC decoder is there but nothing uses it

**Symptom.** Some videos stutter, others play well. The CPU decodes them.

**Check.**
1. `dumpsys media.metrics | grep hevc`: `c2.mtk.hevc.decoder` with
   `errcode=-22, errstate=CONFIGURING`, then `c2.android.hevc.decoder`.
2. `dumpsys media.player`: the MediaTek decoder has `profile/levels: []`.
3. Ask the driver with `VIDIOC_ENUM_FMT` and `VIDIOC_ENUM_FRAMESIZES`. A format
   without a frame size is the fault.

**Cause.** The daemon knows only the private fourcc `H265`. Newer Codec2 blobs ask
for `HEVC`. The profile and level travel in the frame size entry, so the new name
has to be in **both** tables, for the decoder and for the encoder.

**Do.** `vcodec-hevc-framesizes.patch` (phone)

### More video and camera recipes

| Symptom | Do |
|---|---|
| no hardware codec works, the daemon does not answer | the message layout follows the vendor blobs, not the kernel. Blobs for 5.10 need the 5.10 driver, ported to the new API. Do not adapt the new driver field by field |
| rear camera stalls from the second start on | genpd keeps every domain on until `sync_state()`, which never comes when one consumer is missing. The ISP keeps its old state: `scpsys-sync-state.patch` (phone) |
| broken pictures, cache errors on shared buffers | the core dropped `cache_sgt_mapping`, MediaTek importers rely on it: `heaps-keep-mapped.patch` (phone) |
| the kernel stops while it dumps the SCP | with secure dump the region must not be mapped: `scp-secure-dump.patch` (phone) |
| recording starts well and falls to about 13 fps | the stabiliser holds more frames than the recorder has buffers. Lower its look-ahead, here `debug.morpho.eis.delay_num_video` from the default to 5 of 12 (phone) |

## CPU and GPU frequency

| Symptom | Do |
|---|---|
| CPU stays at one frequency, "cannot create duplicate filename" | `cpufreq-duplicate-attribute.patch` (phone) |
| oops in `mt_gpufreq_*` during boot | the power budget driver asks before the GPU driver has probed: `gpufreq-before-probe.patch` (QEMU, phone) |
| crash when a power domain goes off | `clkchk-no-bug.patch`, then find the clock |
| drivers for QoS missing | quoted strings in Makefiles |
| wrong voltages for the CPU | `devinfo` has to be built, it reads the calibration of the chip |

## Heat and power HAL

**Symptom.** Phone hot at idle. `mtkpower` and `logd` near 100 %, the same line
thousands of times in logcat, for example `xgfGetFPS pid:-1 fps:0`.

**Check.** Which ioctl does that thread call? Look at the branch for the disabled
driver. In the old driver the call ends in `wait_event_interruptible()`.

**Do.** Let the calls that wait for an event sleep without the driver as well:
`perf-ioctl-wait.patch` (QEMU). Or port the driver (FPSGO).

**General rule.** For each vendor driver that you leave out: a "get" may return a
value or an error, a "wait" has to wait.

Also check: thermal zones need the interface of this kernel, the CPU isolation
calls of old MediaTek schedulers do not exist, and no `BUG_ON` in thermal code.

### The CPU is never throttled

**Check.** `ls /sys/class/thermal/cooling_device*/type` has no `cpufreq-*`.

**Do.** Without `#cooling-cells` in the CPU nodes no cooling device is registered:
`dts-cpu-cooling-cells.patch` (phone). Then look whether the thermal HAL may write
`cur_state`: owner and SELinux label.

### Do not turn on DRAM scaling as an afterthought

A missing `mtk-dvfsrc-start` module keeps the memory at its highest speed. That
costs power, but it works. Loading the module without correct bandwidth requests
of the display gave hundreds of `RDMA0/OVL0 underflow` and a broken picture. Check
first that the display votes are not zero.

## Charging and battery

Test with a wall charger, for more than 15 minutes, and write down voltage and
current. A computer port shows nothing, and the first minutes can look perfect.

| Symptom | Check | Do |
|---|---|---|
| charging current far above the limit | the "no limit" value -1 is used as a current, the charger clamps it to its maximum | `charger-negative-limit.patch` (build). The same mistake was in two algorithms |
| the battery daemon does not start, or never reports 0 % | the vendor `fuelgauged` speaks an older netlink layout | `battery-fuelgauged-a13.patch` (phone) as a model |
| no charger or battery temperature from the PMIC ADC | `iio_read_channel_processed()` refuses `IIO_VAL_INT_MULTIPLE` | `auxadc-processed.patch` (phone) |
| fast charging stops or never starts | transsion.md, "Fast charging" | |

## Sleep

Compare `/proc/uptime` with the monotonic time of the kernel log over a night. The
difference is the time asleep. When it is zero:

- `/sys/kernel/debug/wakeup_sources`, or `dumpsys suspend_control_internal`
- a driver that takes a wakeup source **inside** its own suspend callback aborts
  every suspend. See `patches/transsion/rfc-suspend.patch` (phone)

## Audio

- "CPU DAI ... not registered", the sound card never appears: the audio DSP is
  turned on but the stock kernel does not use it. Compare `MTK_ADSP` options.
- No sound from the speaker, the amplifier probes: `mtk_spk_set_ext_pa()` does
  nothing until a callback is registered.
  `patches/transsion/sound-aw87xxx-callback.patch` (phone)
- Crash or wrong sound after a deferred probe: the links are static and keep
  pointers to memory of the failed probe. Clear them. See
  `patches/transsion/sound-fs18xx.patch`.

## Modem

| Symptom | Do |
|---|---|
| field-spanning write in `ccci_fsm` | `eccci-flexible-array.patch` |
| `net.tcp_pacing_shift` missing | `ccmni-sysctl-sentinel.patch` |
| SIM vanishes for some seconds | Android restarted and reset the modem. Look for the reason of the restart |
| no SIM at all | the same with the stock kernel? is a card in it? IMEI there? |
| modem never boots, or its ports are missing | which protocol does the modem speak? A gen95 modem (`MOLY.LR13`) needs the `md_id` based stack, not the newest `eccci` |
| calls work, VoLTE does not | rom-side.md, "VoLTE" |
| no 5G | is it offered at this place? `isNrAvailable` in the bug report |

The type of the modem comes from its firmware. Compare
`CCCI_IOC_GET_MD_TYPE` in both logs.

## Shared buffers for old vendor images

Vendor images for 4.19 use `/dev/ion`. A compat layer has to give each caller
its **own** file, as ION did. Otherwise the file carries the SELinux label of
the process that allocated it, and `avc: denied { use }` stops the video daemon.
`ion-share-per-caller.patch` (phone)

## Messages at boot

Small ones that hide real errors in the log:

| Message | Do |
|---|---|
| "mailbox not free" from the display or MDP | the test client of the command queue took the channel. Disable its node: `dts-gce-test-off.patch` |
| debugfs files of the USB PHY exist already | `tphy-debugfs-once.patch` |
| two warnings from the interconnect test client | `patches/common/interconnect-debugfs-client.patch` |
