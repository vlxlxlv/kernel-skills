# Worked examples

From a port of 4.19 to 6.18 on a MediaTek phone. Read them for the way of
thinking.

## A game that "cannot log in": two wrong fixes

1. The log had an SELinux denial for the video decoder right before the game
   closed. Fix built and sent. The video played, the game still closed.
   *Mistake: near in time was taken for the cause.*
2. The next log showed "Could not open .../Metadata/global-metadata.dat". The
   game data was blamed. The user answered that it works on the stock kernel.
   *Mistake: blaming the data without a comparison.*
3. FUSE BPF was turned off, because stock does not have it. No change.
   *Mistake: one difference between two kernels is not yet the cause.*
4. Logs of the same phone with **both kernels** decided it. Stock had one line
   more: vold used sdcardfs. sdcardfs ignores the case of names, f2fs on that
   partition does not.
5. QEMU with a real f2fs image, a folder `metadata` and a request for
   `Metadata`: fails directly, works through sdcardfs. Only then was the port of
   the filesystem finished and sent.

Lesson: step 4 would have been possible on the first day.

## Soft reboot on the stock ROM

- "Random reboot", but the uptime went on: Android restarted, not the kernel.
- First error: `system_server`, thread of the CPU booster of the ROM, "Unknown
  error" from `getProcessGroup`.
- The library reads the cgroup of a task. The log also had "Failed to open
  /dev/stune/...". The stock config has `SCHED_TUNE`, the common kernel dropped
  it.
- Fix: a small controller that provides the hierarchy. The SIM cards that
  disappeared for a while were a result: the restart resets the modem.

## Overheating on the stock ROM only

- CPU at 85 degrees, two processes at 99 %: the power HAL and logd.
- The most frequent log line came 30000 times a second from one thread: a
  question for the frame rate with the answer 0.
- The driver behind the ioctl sleeps until the rate changes. It was turned off,
  and the stub returned at once.
- Six logs of other ROMs did not have the line. That explained why nobody had
  seen it before.
- Fix: the stub sleeps as well. Test in QEMU: the call waits and can be killed.

## Screen stays on the logo, no error anywhere

- pmsg showed Android messages for six minutes, so the kernel was alive.
- The composer sent its list of layers with an ioctl whose struct had grown in
  newer vendor images. DRM accepts every size. The driver read the number of
  layers from a wrong place, found zero and reported success.
- Fix: tell the two layouts apart by their size. Afterwards all other display
  structs were compared with a script.

## A crash that the scanner of the log could not explain

- The camera service died each time a camera was closed. The backtrace ended in
  `fclose()`.
- The disassembly of the HAL showed `fopen()` of a sysfs file and no check of
  the result. The file was in the old kernel source and had been left out of the
  port as "not used".
- Lesson: a file that nothing in the kernel uses can still be an interface.

## Theories that were dropped in time

- "The touch firmware is asked for before `/vendor` is mounted." The log showed
  that it loaded, from the ramdisk.
- "Other panels need another firmware." The names in the stock kernel belonged
  to other phones.
- "The modem type in the config differs from stock." No code used the option.

Each took minutes to check and would have cost a tester an hour.
