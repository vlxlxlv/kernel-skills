# Update a port that already works

New LTS release, new compiler, KernelSU and SUSFS. Tested with 6.18.39 to 6.18.70
on a phone, 17000 commits, one conflict.

## Contents

- Merge the LTS branch
- New clang
- AutoFDO
- KernelSU and SUSFS
- GKI with modules
- Flash without a risk for the data
- What to test afterwards

## Merge the LTS branch

1. `git fetch google android17-6.18-lts`. The clone needs its full history. A
   shallow clone has no usable merge base.
2. Try it without a working tree: `git merge-tree --write-tree HEAD <lts>` lists the
   conflicts in seconds.
3. Resolve them by meaning. A function that moved may have lost an Android vendor
   hook: `git log -S<hook>` shows whether upstream removed it or never had it.
4. Read the files that merged by themselves and that you changed.
5. Commit after the image has booted, as a real merge. Your commits stay as they
   are and nobody has to force-push.

## New clang

- Take the newest folder from Google's `prebuilts/clang/host/linux-x86`, branch
  `mirror-goog-main-llvm-toolchain-source`. `AndroidVersion.txt` has the version.
- Keep the old one next to it, and change one thing at a time if the build fails.
- Compare the old and the new `.config`. Options vanish on purpose:
  `ARM64_BTI_KERNEL` is off with clang 21 and later because of a compiler bug.
- Rebuild **all** modules, also the small ones that are not in the main build.

## AutoFDO

`CONFIG_AUTOFDO_CLANG=y` alone does nothing. The profile of Google is in the tree
and has to be passed:

    make ... CLANG_AUTOFDO_PROFILE=$PWD/gki/aarch64/afdo/kernel.afdo Image.gz modules

Check it: `grep -l fprofile-sample-use out/mm/.*.cmd`. Use an absolute path when you
build with `O=`. Google measured about 4 % faster app starts on its own phones.
This is a compiler input, not a tweak, so it also fits the rules of LineageOS.

## KernelSU and SUSFS

Keep them out of the kernel repository. Build from an overlay: mount an `overlayfs`
over the source in a private mount namespace, and apply the patch only to copies of
the files that it changes.

SUSFS has patches up to 6.12. What a port to 6.18 has to change:

- mount IDs come from an XArray (`mnt_id_xa`), not from an IDA
- its private bits collide with new flags. Compare every constant with the header
  of this kernel, for example the last `LOOKUP_*` flag
- a check has to come before **each** place where a hidden dentry leaves the
  function. Moved code opens a gap that no compiler sees

Regenerate the patch after an LTS merge and apply it with `-F0`. Fuzz puts a
security check in the wrong place without a word.

## GKI with modules

- Vendor modules, kernel and `vendor_dlkm` belong together. Flash them as a set.
- Compare the CRC of all symbols, run `depmod`, and compare `vermagic`.
- The overlay in `dtbo` changes the device tree of `vendor_boot`. Apply it with
  `fdtoverlay` and compare the result, not the two files.
- `vbmeta` has to match the images. Sign the chain again and check it before
  flashing.

## Flash without a risk for the data

- Check first: right product, slot, userspace fastboot, hashes, no call active,
  battery.
- Flash only the partitions of the kernel. Afterwards read them back on the phone
  and compare the hashes.
- Never restart the framework with `stop` and `start` on a phone in use, and never
  mount something over the APK of an installed app. Android can take that for a
  damaged system, show the recovery, and the user loses apps or data there.
- Tell the user beforehand: do **not** choose "Factory data reset".

## What to test afterwards

| After | Test |
|---|---|
| 1 minute | boots, hashes, no underflow, no kCFI failure, all modules there |
| 5 minutes | calls, VoLTE, WiFi, camera with a **saved** photo and video |
| 30 minutes | wall charger over its whole time, a game |
| one night | sleep, battery, WiFi connection |
