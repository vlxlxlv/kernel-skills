---
name: kernel-bringup
description: Bring a newer Linux kernel (Android common, GKI or LTS, for example 5.10, 6.6, 6.12, 6.18) up on an existing Android phone whose vendor image was made for an older kernel, from the audit to a phone that is usable every day. Use it whenever someone wants to port, upgrade or forward-port a phone kernel, move from 4.x to 5.x or 6.x, build a vendor kernel inline without modules, fix a kernel that builds but hangs at the logo, or make WiFi, Bluetooth, camera, touch, audio, USB, modem or storage work on a new kernel. Written on a MediaTek/Transsion port (MT6877, 4.19 to 6.18), the method holds for other SoCs. Also use it when cleaning up the commit history of such a tree for LineageOS.
---

# Kernel bringup on an Android phone

The hard part is not the build. A kernel that builds and boots still meets a
vendor image that expects the **old** kernel: its ioctls, sysfs files, cgroups,
filesystems and device tree. Most bugs of a port are such a missing or changed
interface, and the stock kernel is the documentation for it.

Related skills: `kernel-fixes` (known problems with steps and patches),
`kernel-qemu-test` (try it before a phone sees it) and `kernel-log-debugging`
(find the cause from a tester's logs).

## Overview

```mermaid
flowchart TD
    A([Start]) --> B[/Input: stock images, old source, reference port/]
    B --> C[Audit: parts, drivers, bootloader limits]
    C --> D[Google kernel + SoC drivers + board]
    D --> E{Does it build?}
    E -- No --> F[Use the current API]
    F --> E
    E -- Yes --> G{Does it boot in QEMU?}
    G -- No --> H[Fix the crash]
    H --> E
    G -- Yes --> I[/Output: image for a tester/]
    I --> J{Home screen, and all parts work?}
    J -- No --> K[Compare with the stock kernel, fix the first error]
    K --> E
    J -- Yes --> L[Clean history, defconfig last]
    L --> M([End])
```

## Rules that save the most time

1. **Collect the references first.** Without them every problem is a guess:
   - the stock `boot` image: kernel `Image`, its config
     (`scripts/extract-ikconfig`), its device tree
   - the stock `dtbo` and, if possible, the vendor image
   - the old vendor kernel source, even if it is incomplete
   - a newer kernel for the **same SoC** from another phone, if one exists. It
     has the SoC drivers already ported and saves months.
   - the bootloader, for its limits (size, load addresses, command line)
2. **Do what stock does.** When something differs, copy the behaviour of the
   stock kernel, not of the phone that your SoC drivers come from. Limits of
   regulators are the dangerous case: a wrong voltage can destroy hardware.
3. **Compare, do not recall.** Diff the ioctl structs, configs and device trees
   with a script. A struct that looks the same can have another size.
4. **Prefer the driver of the common kernel** where it supports the hardware
   (T-PHY, xHCI, MMC, watchdog, keys). Port vendor drivers only where the
   vendor image or the hardware needs them.
5. **Say what is proven.** Keep three states apart: builds, runs in QEMU, works
   on the phone. Only the last one counts for the user.

## Order of work

### 1. Audit, without a build

- Which board, which revisions, which panels, sensors, touch and charger
  chips? The stock device tree and overlay tell, marketing names do not.
- For each stock driver: is it in the common kernel, in the reference port, or
  only in the old source? The last group is the real work.
- Is a kernel module in the vendor image needed? If not, build all of it in.
- Read the limits of the bootloader. Partition size and load addresses decide
  whether a big kernel fits. If the recovery lives in `boot`, both have to fit.

### 2. Base and history

- Start from the unmodified Android common branch, with its history.
- Bring in the SoC port with the original authors, then the board.
- Make small commits from the first day. Splitting them later costs more.
  See [references/history.md](references/history.md).

### 3. Build

- Use the clang that Google uses for the branch.
- Compile single directories first, then everything.
- Do not silence a warning about a wrong prototype or a missing return. With
  CFI and hardened copies these become crashes at runtime.
- Vendor Makefiles and Kconfig files hide traps, for example string compares
  with quotes and options that are selected behind your back. Check the final
  `.config` and that the object files exist, not only the defconfig.

### 4. QEMU before the phone

Boot the real `Image` in QEMU. It finds crashes in init calls, bad device tree
handling and broken generic code in a minute, and it needs no tester. It does
not test hardware. See the `kernel-qemu-test` skill.

### 5. First boot on the phone

- Always have a way back: the tester keeps the old `boot` image, and nobody
  flashes `dtbo` or `vbmeta` without need.
- Make the log survive before you need it: ramoops at the address that the
  bootloader uses, console and pmsg. Test it once with a kernel that works.
- Recovery is a good first target. It needs display, touch, USB and storage,
  but no vendor services.
- A long press of the power button cuts the power of the RAM and with it the
  log. Give the tester a warm reset, for example `sysrq.reset_seq` with both
  volume keys.

### 6. Android, one layer at a time

Work in this order, because each step hides the next one:

| Step | Proof |
|---|---|
| kernel reaches init | "Run /init" in the log |
| SELinux loaded, firmware loads | no `firmware_load` denials |
| `/data` mounts and decrypts | vold messages |
| display and GPU | boot animation |
| `system_server` stays up | home screen for 10 minutes |
| USB and ADB | from here on logs are easy, do it early |
| radios, audio, camera, sensors | a test by a person |
| suspend, heat, battery | hours, not minutes |

"It boots" on one ROM proves little for another one. AOSP, a ported ROM and the
stock ROM use different interfaces of the same kernel. The stock ROM usually
needs the most vendor interfaces.

### 7. When it breaks

Read [references/traps.md](references/traps.md). It lists symptoms of this kind
of port with their causes. Check there before you start a long search.

For the fixes themselves, with steps and patches, use the `kernel-fixes` skill.

### 8. When it works: keep it current

[references/updating.md](references/updating.md): merge a new LTS release, change the
compiler, use the AutoFDO profile, add KernelSU and SUSFS, and flash without a risk
for the data of the user.

## Before you hand out an image

- The tree is clean and the version string in the image has its commit hash.
- Unpack the finished image and compare each part with what you built.
- The size fits, header, addresses and command line are the ones of the image
  that worked before.
- It passed the QEMU test. Say which parts QEMU cannot show.
- The message to the tester has the MD5, how to flash, how to go back, what to
  test first and how to get the log. If the change touches storage, ask for a
  backup first.
