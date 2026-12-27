# Apply this to another device

## Contents

- The way through
- 1. Collect
- 2. Compare with the reference port
- 3. Build
- 4. Known problems
- 5. QEMU, image, phone
- Device sheet

## The way through

```mermaid
flowchart TD
    A([Start]) --> B[/Input: stock boot, dtbo, vendor, old source/]
    B --> C[Fill in the device sheet]
    C --> D{Is there a newer kernel for the same SoC?}
    D -- Yes --> E[Use its SoC drivers on the Google kernel]
    D -- No --> F[Port the SoC drivers from the old source first]
    E --> G[Import the board: device tree, panel, touch, camera, charger]
    F --> G
    G --> H[Run check-tree.sh and config-diff.sh]
    H --> I[Apply the recipes whose check is true]
    I --> J{Does it build?}
    J -- No --> K[Look up the error in linux-6.18.md]
    K --> J
    J -- Yes --> L{Does it pass in QEMU?}
    L -- No --> M[Fix the crash]
    M --> J
    L -- Yes --> N[/Output: image for one tester/]
    N --> O{Does it work on the phone?}
    O -- No --> P[/Input: log of the tester/]
    P --> Q[Find the cause, look for a recipe]
    Q --> J
    O -- Yes --> R{Tested on each ROM type?}
    R -- No --> N
    R -- Yes --> S([End])
```

## 1. Collect

1. `boot`, `dtbo`, `vendor_boot`, `vbmeta` and `lk` of the **same** stock
   version, for each model of the family.
2. Config: `scripts/extract-ikconfig Image > stock.config`.
3. Device tree: `dtc -I dtb -O dts` for the base and each overlay. Merge them
   with `fdtoverlay` to see what the phone really uses.
4. A `getprop`, `dmesg` and `logcat` from the phone with the stock kernel. This
   is your reference for every later comparison.

Fill in the sheet at the end of this file. Empty lines show what you still guess.

## 2. Compare with the reference port

| Your SoC | Expect |
|---|---|
| the same as the port | drivers fit, only the board changes |
| same generation (MT6853, MT6873, MT6877, MT6893) | same driver versions, other tables for clocks, power and DVFS |
| another one | take the method and the API recipes, not the values |

For each board part write down: compatible string, bus and address, which driver
the stock kernel uses, and whether the new tree has it. The list of parts without
a driver is your work plan.

## 3. Build

1. Google's kernel, unmodified, with its clang. It has to build before you add
   anything.
2. Add the SoC, then the board. Compile one directory at a time.
3. Turn `-Werror` in vendor Makefiles off, but read the warnings about
   prototypes and wrong pointer types.
4. Check that the drivers are really in: `nm vmlinux | grep nvt_ts_probe`. A
   quoted string in a Makefile leaves a driver out without a message.

## 4. Known problems

Go through these before the first boot. Each costs a tester a round otherwise.

- [ ] `check-tree.sh` has no hit left that you cannot explain
- [ ] `config-diff.sh`: each vendor option that is missing is a decision
- [ ] ioctl structs compared with the old kernel (mediatek.md, "Compare ioctls")
- [ ] regulator limits compared with stock (transsion.md)
- [ ] mount options in the fstab of the vendor are known to the kernel
- [ ] sdcardfs and schedtune are there if the stock config has them
- [ ] ramoops at the address of the bootloader, tested once

## 5. QEMU, image, phone

Use `kernel-qemu-test`, then build the image with the header, addresses and
command line of the stock image. Leave `dtbo` alone. Then `kernel-log-debugging`
for the messages to the tester and for their logs.

Test all ROM types that people use: AOSP based, ported, stock. The stock ROM
uses the most vendor interfaces and shows other bugs than AOSP.

## Device sheet

```text
Name, codename, models      :
SoC, stock kernel version   :
Stock ROM version(s)        :
Partitions                  : A/B?  boot size?  recovery in boot?  vendor_boot?
Boot image                  : header v?  page size?  kernel / ramdisk / dtb address
Bootloader limits           : largest kernel?  largest dtb?  command line length?
ramoops                     : address, size, console and pmsg size
Panel(s)                    : compatible, controller, refresh rates
Touch                       : controller, bus, firmware file, chip IDs
Cameras                     : sensors, power supply, EEPROM size
Flash LED                   : chip, bus, channels
Fingerprint                 : vendor, bus, supply and its limits
NFC                         : chip, bus, address
Charger, charge pump        :
Audio amplifier             : chip, bus.  Audio DSP used?
Storage                     : UFS or eMMC.  /data: f2fs with case folding?
Fstab                       : unusual mount options
vold in the log             : sdcardfs, FUSE BPF or bind mount?
Vendor image                : generation, which display ioctl layout?
Works on the stock kernel   : (list, tested by whom)
```

`/data` with case folding: `cat /sys/fs/f2fs/<device>/features` on the phone, or
`dump.f2fs` in a recovery.
