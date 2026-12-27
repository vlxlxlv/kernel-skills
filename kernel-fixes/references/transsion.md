# Transsion recipes

Infinix, Tecno and itel phones with XOS, HiOS or an AOSP ROM on their vendor
image. Found on X6815C/X6815D and X6837. The interfaces are the same on many models of the
same Android version, so check them on yours.

## Contents

- What the ROM expects from the kernel
- Soft reboot in XOS
- /data does not mount
- Android/data: an app closes at the start
- Camera service crashes when a camera closes
- Torch and flash
- Touch
- Fingerprint and regulator limits
- Camera calibration
- Night mode takes a black photo
- Fast charging
- NFC
- Audio amplifier
- Boot image, dtbo, recovery
- Files that only write a log line

## What the ROM expects from the kernel

Check these on every Transsion phone before the first boot. The stock config and
the fstab of the vendor tell.

```mermaid
flowchart TD
    A([Start]) --> B[/Input: stock config, fstab, stock log/]
    B --> C{tran_gc in the fstab?}
    C -- Yes --> D[Add the f2fs mount option]
    C -- No --> E{SCHED_TUNE=y?}
    D --> E
    E -- Yes --> F[Add the schedtune controller]
    E -- No --> G{SDCARD_FS=y and no case folding on /data?}
    F --> G
    G -- Yes --> H[Add sdcardfs, turn FUSE_BPF off]
    G -- No --> I{Torch class used by the camera HAL?}
    H --> I
    I -- Yes --> J[Add torch_level]
    I -- No --> K[/Output: list of TRAN options still missing/]
    J --> K
    K --> L([End])
```

`config-diff.sh` lists the missing `CONFIG_TRAN_*` options. Most add features and
are not needed. Look for the ones whose files or ioctls user space opens.

## Soft reboot in XOS

**Symptom.** Back to the boot animation after a minute, kernel uptime goes on:

    FATAL EXCEPTION IN SYSTEM PROCESS: TranCPUBoosterThread
    RuntimeException: Unknown error  at android.os.Process.getProcessGroup

**Cause.** The ROM sorts its tasks into `/dev/stune`. Google removed schedtune.

**Do.** `patches/common/schedtune.patch`, `CONFIG_CGROUP_SCHEDTUNE=y`. The values
have no effect, the groups are what counts. (QEMU)

**Test.** `mount -t cgroup -o schedtune none /dev/stune`, make a group, move a
task into it, read `/proc/<pid>/cgroup`.

## /data does not mount

**Check.** `grep tran_gc fstab.*` in the vendor image.

**Do.** `patches/common/f2fs-tran-gc.patch`. It accepts the option and turns
background GC on, which is the default. (phone)

## Android/data: an app closes at the start

**Symptom.** Mostly big games. "Could not open /storage/emulated/0/Android/data/..."
for a file that is there. Works with the stock kernel.

**Check.** Compare the vold lines of both kernels. Stock says "FUSE BPF
unavailable and sdcardfs supported; forcing sdcardfs".

**Cause.** `/data` was formatted without case folding. sdcardfs hides that, a bind
mount of f2fs does not.

**Do.**
1. `patches/common/sdcardfs-1.patch`, then `sdcardfs-2.patch`. The first one is the old
   source, only both together build.
2. `CONFIG_SDCARD_FS=y`, and `CONFIG_FUSE_BPF` off, because vold prefers it.
3. Tell testers to make a backup. It handles their files.

(QEMU, on a real f2fs image)

**Differences to the old driver.** All views share one set of options. Access to
the directories of all apps goes through `ext_data_rw` and `ext_obb_rw`.

## Camera service crashes when a camera closes

**Symptom.** A pop-up when you switch between front and back camera. Abort in
`fclose()` below `Hal3ARawImp::uninit()`.

**Cause.** The HAL opens `/sys/class/torch/torch/torch_level` without a check.

**Do.** `torch-level-node.patch` (phone)

## Torch and flash

The driver probes but no torch exists: the core has a table of channels per
driver name in `flashlight-device.c`. Add yours with the numbers of the old
kernel. `flashlight-aw3644-channels.patch` (phone). The AW36515 is register
compatible with the AW3644: `flashlight-aw36515.patch` (phone)

OCP81375: `flashlight-ocp81375-channels.patch` (phone)

## Touch

Controllers in the panel (NT36xxx and similar) have no flash. Without firmware
they are dead, and a reset of the panel erases it.

| Symptom | Check | Do |
|---|---|---|
| dead on all units | firmware name, SPI bus, interrupt | compare with stock |
| dead after boot, works after screen off and on | was the firmware there when the driver asked? | ask again later: `touch-firmware-retry.patch` (build) |
| dead on some units | compare the table of chip IDs with the one **in the stock kernel**, including the memory map each entry points to | `touch-nt36672c-chip-ids.patch` (build) |
| works, but not after the screen was off | is the resume function called? | use the display notifier |

A generic entry in the ID table that matches first gives a wrong memory map. Then
the driver binds and touch still does not work.

Firmware names with other panel vendors in the stock kernel often belong to
other phones that share it. Check with the list of panels for your project.

## Fingerprint and regulator limits

**Symptom.** The sensor reads 0000 as its ID.

**Check.** `regulator-min/max-microvolt` of each supply against the stock device
tree. Drivers set the upper limit, so a limit that is too wide is a wrong voltage.

**Do.** `dts-regulator-limits.patch` shows the form. **Use the numbers of your
stock device tree.** Do the same for the storage, camera and panel supplies.

If it stays dead, try the stock kernel on the same phone. The sensor may be
broken or of another kind. Transsion uses several vendors for one model.

## Camera calibration

- `cam-cal-request-layout.patch`: an additional field had changed the ioctl.
- `cam-cal-16k.patch`: sensors that are not listed can only be read up to 8K. Take
  the size of the EEPROM of your sensors.

## Night mode takes a black photo

**Symptom.** Super Night in the Transsion camera saves a file, but it is black and
small. The other modes work.

**Check.** During the capture the camera service writes:

    KSSupernightProvider: cannot open tran_imgsensor_info!!!
    AncSDK: Invalid path for lib_adapter!, path: libanc_hdr_adapter__back_g97.so
    KSSupernightProvider: process_images failed!

The name between the two underscores is empty.

**Cause.** The algorithm reads the module names of the sensors from
`/sys/devices/virtual/sensordrv/tran_imgsensor/tran_imgsensor_info`:

    BACK_CAMERA=<sensor>_<module code>
    FRONT_CAMERA=<sensor>_<module code>

**Do.** Provide the file: `tran-imgsensor-info.patch` (build). Take the names from
the libraries in **your** vendor image, `ls vendor/lib64/libanc_hdr_adapter_*`. If
there is more than one module per sensor, read the code from the EEPROM.

**Test it before you ship it.** You can try the file without a new kernel: mount a
tmpfs with the SELinux context of the directory over
`/sys/devices/virtual/sensordrv`, put the file there, take a photo, unmount. On the
X6837 the library then loads and merges the frames, but its denoiser aborts with
`GetKernel failed ... ConvertC1ToC4`, an OpenCL program that the newer GPU blobs of
that ROM do not provide. The camera service crashes, which is worse than a black
photo. So the file alone is only half of the fix, and the second half is open.

**Do not mix it up.** The app also asks for the services `transsion.campostalgo`
and `IBGService`. They belong to the stock system image and are missing on AOSP.
That costs post-processing, it does not make a photo black.

## Fast charging

Adapters for these phones speak RFC over D+ and D-, besides PD and PPS.

| Symptom | Cause | Do |
|---|---|---|
| fast for about 10 minutes, then 5 V and 2 A | the adapter limits how long it gives full power. Stock goes on with 70 % of the rated power, a port that stops loses the session | `pe5-power-duration.patch` (build, follows the disassembly of the stock module) |
| the phone never sleeps with this driver loaded | the wakeup source in the suspend callback | `rfc-suspend.patch` (phone) |
| stays at 5 V, authentication is repeated for ever | the 9 V fallback never gets its turn | `pe5-auth-fallback.patch` (build) |
| charging reacts late after some days | an interrupt handler returned `IRQ_NONE`, the kernel turned the line off | `sc8950-irq-handled.patch` (phone) |
| other current than stock above 4.2 V, or with an old battery | limits that only the stock driver reads from the overlay | `pe5-charging-limits.patch` (phone) |

Read the limits from the **live** device tree (`/proc/device-tree`), not from the
base file. The `dtbo` changes them. Do not raise a limit above stock.

## NFC

If the stock overlay has a second node with the same I2C address
(`mediatek,nfc` and `nxp,pn544` at 0x28), the first one takes it and the NXP
driver never binds. Only a changed overlay helps, so leave NFC for later.

## Audio amplifier

FourSemi FS18xx: `sound-fs18xx.patch`. Add its type at the **end** of the list of
amplifiers, the numbers are used elsewhere.

Awinic AW87xxx: register the speaker callback (`sound-aw87xxx-callback.patch`,
phone). The audio HAL picks a profile by its position in the list, so offer the
items in the order of the stock driver: `sound-amplifier-scenes.patch` (phone).

## Boot image, dtbo, recovery

- Leave the `dtbo` of the phone alone. It has nodes that your source does not have.
- Older models keep the recovery in `boot`. The image needs both and has to fit:
  compress the ramdisk with xz, and turn pointer authentication off on CPUs
  without it. That saves several megabytes of unwind tables.
- Read the limits in `lk`: kernel size, device tree size, length of the command
  line. Take the addresses from the stock image.
- A ROM made for 4.19 may mount the memory controller of cgroup v1: `MEMCG_V1=y`.
- For the log: `sysrq_always_enabled sysrq.reset_seq=115,114
  sysrq.sysrq_downtime_ms=3000` restarts the phone with both volume keys and keeps
  the RAM.

## Files that only write a log line

`/sys/pnpmgr/*`, `/proc/bootprof` and `/proc/gesture_function` are missing without
the Transsion drivers. The ROM writes a line and goes on. They are no reason for a
crash, so do not start there.
