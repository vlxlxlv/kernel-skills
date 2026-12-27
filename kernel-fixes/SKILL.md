---
name: kernel-fixes
description: Ready fixes with steps and patches for Android kernels on MediaTek and Transsion phones (Infinix, Tecno, itel) and for moving vendor drivers to Linux 6.x up to 6.18. Use it whenever a MediaTek or Transsion kernel does not build on a newer version, or when a ported kernel shows a known symptom such as a frozen logo, soft reboot in XOS or HiOS, overheating, dead WiFi, Bluetooth, USB, touch, torch, camera, SD card or fingerprint, WiFi that drops by itself, slow or aborted fast charging, stuttering video, a black night photo, missing VoLTE, apps that close by themselves, a game that closes at the start, or /data that does not mount. Also use it at the start of a port to another device, to check a kernel tree for all known problems at once.
---

# Known fixes for MediaTek, Transsion and Linux 6.18

A collection of problems that were found and fixed on two real ports: Infinix
X6815C/X6815D (MT6877, 4.19 to 6.18, all built in) and Infinix X6837 (MT6789, 6.12 to
6.18, GKI with modules and vendor blobs for 5.10). Each recipe has the symptom, a check for
**your** device, the steps and, mostly, a patch.

## Which file to read

| You have | Read |
|---|---|
| a new device, nothing done yet | [references/new-device.md](references/new-device.md) |
| build errors on 6.x, or an old API | [references/linux-6.18.md](references/linux-6.18.md) |
| a MediaTek phone that builds but misbehaves | [references/mediatek.md](references/mediatek.md) |
| an Infinix, Tecno or itel phone, or XOS/HiOS | [references/transsion.md](references/transsion.md) |
| apps that close, VoLTE, blur, missing ADB | [references/rom-side.md](references/rom-side.md) |

Search by symptom first. Read only the file that you need.

## How to apply a recipe

```mermaid
flowchart TD
    A([Start]) --> B[/Input: symptom or hit of check-tree.sh/]
    B --> C[Find the recipe]
    C --> D[Run its check on this device]
    D --> E{Does the check confirm it?}
    E -- No --> F[Leave the code alone, try the next recipe]
    F --> C
    E -- Yes --> G{Does the patch apply?}
    G -- Yes --> H[Apply it, compare values with the stock kernel]
    G -- No --> I[Make the same change by hand from the steps]
    H --> J[Build, then test in QEMU]
    I --> J
    J --> K[/Output: one commit with the reason/]
    K --> L([End])
```

The check comes first for a reason: two phones with the same symptom often have
different causes, and a patch for the wrong cause hides the real one.

## Tools

    scripts/check-tree.sh -o out <kernel tree>       # old APIs, missing ROM interfaces
    scripts/config-diff.sh stock.config out/.config  # what stock has and you do not

Both only read. A hit is a place to look at, not a proven bug.

## Patches

| Folder | Use |
|---|---|
| `patches/common/` | apply to a plain Google `android17-6.18-lts` tree. Tested with 6.18.70 |
| `patches/mediatek/` | need the MediaTek vendor drivers in the tree. Take them as a model if the paths differ |
| `patches/transsion/` | need the board drivers of a Transsion phone |

Some patches come from a tree with the vendor drivers in a repository of their own.
Their paths start at that repository, so apply them there or with `git am
--directory=<folder>`.

    git am --3way patches/common/schedtune.patch
    git am patches/common/sdcardfs-1.patch patches/common/sdcardfs-2.patch

They are kernel code under GPL-2.0. Keep the author and the `Signed-off-by`
lines, and add your own. The options have to be turned on in your defconfig.

## What has to come from your device

Never copy these from another phone, not even from the same SoC. Take them from
the stock device tree, overlay or kernel of **your** device:

- voltages and current limits of all regulators and chargers
- GPIO, interrupt and I2C or SPI bus numbers
- panel init sequence, timings and pixel clock
- chip IDs, camera sensor list and calibration sizes
- ramoops address and the load addresses of the bootloader
- thermal limits

A wrong voltage can damage a part for good.

## How sure is each fix

The recipes say it: **phone** means that a tester confirmed it, **QEMU** that it
passed a test without the phone, **build** that it only compiles. Tell the user
which one applies, and do not turn "QEMU" into "works".
