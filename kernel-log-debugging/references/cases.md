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

## WiFi that dropped although the signal was perfect

- The first logs showed many `locally_generated=1`. They came from our own tests and
  restarts. *Mistake: old logs were read without asking what we did that day.*
- Two real drops said `local_gen=false reason=6`: the access point sent the deauth. "The
  router throws the phone out" was the next wrong answer.
- A laptop on the same access point stayed connected at both times, and the hourly
  key renewal kept its minute. So the router had not restarted.
- The new kernel had a quieter WiFi log, without the address of the frame. A log from
  a day before, with the old level, had it: the deauth was for **another** address.
- The driver skipped the address check for group addresses. After the fix the same
  frames arrived again, six in a row, and the connection stayed.
- Lessons: use a second device as a control. Keep logs from before you made them
  quieter.

## Fast charging that "works"

- The user reported 20 to 60 % in 30 minutes and was happy. The kernel log said: 4.3 A
  for ten minutes, then 5 V and 2 A until the end.
- The port stopped when the time of the adapter was over. The code had a comment that
  this was the behaviour of stock.
- The stock module still had its symbols. The function of 75 instructions sets a flag,
  lowers the power to 70 % and returns "go on".
- Lessons: measure over the whole time. Disassemble the function instead of trusting
  a comment, also your own.

## An app that "crashes" and never crashed

- No tombstone, no panic. The app was gone after 25 seconds each time.
- lmkd had killed it with 85 % of the swap free, because of two properties in the
  device tree. The same reason stood behind older reports about memory.
- We had "fixed" these properties a day before and said so, but lmkd had started
  before the module set them. *Mistake: success was reported from the file, not from
  the running process.*

## A black photo, after two tests that tested nothing

- First test: "no photo is saved". The tap had hit the button next to the mode.
- Second test: the same result. The screen had locked itself during the test.
- Third test: screen kept on, mode read back from the screen, tap position taken from
  `uiautomator`. Now a file was saved, so the claim from before was withdrawn.
- The file was small. Its brightness was 0, a photo of another mode at the same
  place was normal. The camera service had written that a sysfs file was missing.
- The file was faked with a tmpfs, no flash. First try: still black, because the label
  was wrong and SELinux refused it. Second try: the library loaded, and then the
  camera service crashed in OpenCL. The finished image was kept back.
- Lesson: a first missing piece can hide a second one. Try a fix in the cheapest way
  that shows the whole chain. And before you believe a failed test, prove that it ran. Look at the result, not
  only whether a file exists.

## Theories that were dropped in time

- "The touch firmware is asked for before `/vendor` is mounted." The log showed
  that it loaded, from the ramdisk.
- "Other panels need another firmware." The names in the stock kernel belonged
  to other phones.
- "The modem type in the config differs from stock." No code used the option.

Each took minutes to check and would have cost a tester an hour.
