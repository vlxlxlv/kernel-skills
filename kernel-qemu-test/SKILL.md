---
name: kernel-qemu-test
description: Boot and test an arm64 phone kernel in QEMU without the phone, and read its log and test results out of guest memory. Use it after every kernel build and before an image goes to a tester, and whenever someone asks to test a kernel, reproduce an oops, check an init crash, a filesystem, a cgroup, an ioctl or a device tree change without hardware, or says that a kernel gives no output in QEMU. Works with vendor and GKI kernels that have no driver for a QEMU console.
---

# Test a phone kernel in QEMU

A tester needs an hour for one flash, QEMU needs a minute. Run the **same
`Image`** that goes on the phone, so the result is about the real config and
compiler.

| QEMU shows | QEMU cannot show |
|---|---|
| crashes in init calls and probes | whether a chip answers |
| device tree parsing, with nodes copied in | voltages, timing, interrupts of the SoC |
| filesystems, VFS, cgroups, SELinux, procfs and sysfs | display, touch, camera, audio, radio |
| whether an ioctl sleeps, fails or crashes | heat, suspend, battery |

Say this in the report. "Passed in QEMU" never means "works on the phone".

## Overview

```mermaid
flowchart TD
    A([Start]) --> B[/Input: Image, ramdisk, test.sh/]
    B --> C[mkramdisk.sh adds the test and kt]
    C --> D[qrun.sh starts QEMU and saves the RAM]
    D --> E{Did init start?}
    E -- No --> F[Read the end of klog.txt: add -M, -w or initcall_blacklist]
    F --> D
    E -- Yes --> G{Does the test fail without the fix?}
    G -- No --> H[The test proves nothing, make it closer to the phone]
    H --> C
    G -- Yes --> I[Run it with the fix]
    I --> J{Passed, and no kernel faults?}
    J -- No --> K[Correct the fix]
    K --> I
    J -- Yes --> L[/Output: result, and what was not covered/]
    L --> M([End])
```

## Tools

`scripts/` holds everything. It needs `qemu-system-arm` (package name, with
`qemu-system-aarch64`), `dtc`, aarch64 binutils, `cpio`, `python3`, and `clang`
with `lld` or an aarch64 gcc.

| File | Job |
|---|---|
| `qrun.sh` | starts QEMU, saves the RAM, prints test output and kernel faults |
| `klog.py` | finds the kernel log in a RAM dump, without symbols |
| `kt.c` | init and test tools without a libc: run as an app, ioctl test, stress |
| `mkramdisk.sh` | adds `kt` and your `test.sh` to a ramdisk |
| `example-test.sh` | a test to copy |

There is no console on purpose. Phone kernels are built without the UART and
virtio drivers of QEMU, and turning them on would test another kernel.

## Quick start

    cd scripts
    ./mkramdisk.sh example-test.sh rd.img recovery-ramdisk.xz
    ./qrun.sh -k out/arch/arm64/boot/Image -r rd.img -a "rdinit=/kt" -t 45

The base ramdisk of a recovery image is useful: it has a shell, `toybox`,
`make_f2fs` and the policy. `test.sh` needs a shell from the base, without one
the test only proves that the kernel reaches init.

Pipe the output of the test through `/kt log`, as the example does. Only those
lines are found again. Results: the lines after `== test output`, then `== kernel faults`, and the
complete log in `qemu-out/klog.txt`.

## Make a vendor kernel start

Vendor drivers assume their SoC. Go step by step, and look at the last lines of
the log each time:

1. **Boot without changes.** With the device tree of QEMU most vendor drivers
   do not probe.
2. **A driver touches a fixed address and dies.** Add `-M`. It puts RAM at
   0x10000000-0x1fffffff, where MediaTek has its registers. Set a register that
   has to have a value with `-w 0x1f810078=0x2`.
3. **An init call waits for hardware forever.** Skip it with
   `initcall_blacklist=name1,name2` in `-a`. `initcall_debug` shows the last
   one that started. Write down what you skip, those drivers are not tested.
4. **Test a driver with its device tree node.** Give `-d` a script that copies
   the node from the device tree of the phone into the one of QEMU. Give it
   free phandles, map its registers into the RAM window and replace clocks and
   regulators with fixed ones. This finds NULL pointers and wrong orders.

A warning that comes from missing hardware is noise. Compare with the log of a
build that works on the phone before you call it a bug. For example, a CPU
frequency driver warns when its node is not in the device tree of QEMU.

## Write a test

Start with the failure, then the fix:

1. Rebuild the situation of the phone as closely as possible: the same
   filesystem, mount options, owners, modes and UIDs.
2. **Show that it fails without the fix.** A test that never failed proves
   nothing.
3. Run it with the fix.
4. Try the neighbours: another app must still be refused, the data must be the
   same after a copy, unmounting must work and release the lower filesystem.
5. Put load on it with several tasks (`kt stress`, or your own loop in C).

`kt` helps with the parts that a shell cannot do:

    /kt as 10309 10309 /system/bin/cat FILE     # like an app, without rights
    /kt blocks /proc/driver/x 0x40286711        # waits / returned at once
    /kt stress /mnt/dir                         # 4 tasks

`blocks` matters more than it looks. An ioctl that returns at once instead of
waiting makes a HAL spin and the phone hot.

## Traps

- **No test output.** `/dev/null` and `/dev/kmsg` do not exist until devtmpfs is
  mounted, so a redirect fails silently and the command never runs. `kt` as init
  mounts them first. Many recovery programs are packed with UPX and need
  `/proc` to start.
- **It looks like a hang.** First check that the guest really had its time:
  `qrun.sh` prints "ran for 60 of 60 seconds". Then whether that was enough. Each
  start of a packed program costs a third of a second under emulation. Do loops
  in C, not in shell, and raise `-t`.
- **The log stops in the middle.** Search the RAM dump itself (`-K`, then
  `grep -a`) before you believe that the kernel stopped.
- **Shell names.** `mksh` has aliases, for example `r`.
- **`umount` of toybox frees the loop device too.** Use `-D` to mount the image
  again.
- **Old files.** Put the build that you test into a new place and check the
  version string in the output.
- `initcall_blacklist` and `rdinit` are for the test only. They must not end up
  in the command line of the image.

## Report

Write what was run, what came out and what was not covered:

    Image 6.18.70-gXXXXXXXX, QEMU virt, 4 CPUs
    schedtune: mounts, tasks move between groups: ok
    FPS ioctl: waited, can be killed: ok (before the fix: returned at once)
    faults: none. Skipped init calls: ...
    Not covered: the HAL on the phone, temperature
