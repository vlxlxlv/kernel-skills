# When the kernel is not the cause

Problems that testers report as kernel bugs, and that sit in the ROM, in its
settings or between both. Found on a MT6789 phone with an AOSP based ROM.

## Contents

- Apps close by themselves
- VoLTE
- Display and blur
- ADB or developer options vanish
- Camera apps of other vendors
- SELinux on a new Android version

## Apps close by themselves

**Symptom.** Big apps "crash" after 20 to 30 seconds, without a tombstone.

**Check.** `logcat -b events | grep -i lmk` and `logcat | grep lowmemorykiller`. A
kill with most of the swap still free is a wrong threshold, not a full memory.

**Cause here.** `ro.lmk.swap_free_low_percentage=100` made lmkd treat swap as
always full. `stall_limit_critical=40` killed at the first short stall. 105 of 107
kills had this reason.

**Do.** Remove both and use the defaults of Android (phone). Before you blame a
driver or `ashmem`, count the kills and their reasons.

**Trap.** lmkd reads its properties once, at start. A Magisk or KernelSU module
sets them too late. Use `setprop lmkd.reinit 1` for a test, and check that the new
value is in use before you report success.

## VoLTE

Calls and data work, VoLTE never registers. Check in this order:

1. **Do the daemons run?** `volte_imsm_93`, `volte_imcb`, `volte_stack`,
   `volte_ua`, `volte_md_status`. They come from the vendor image.
2. **Do they fit the modem?** Daemons and modem firmware speak a versioned
   protocol. Newer blobs with an older modem are refused. Take both from the same
   release, or ship the modem with the ROM.
3. **SELinux.** New Android versions check the netlink permissions per message.
   `netdomain` only allows the `RTM_GET*` messages, so `volte_imsm_93` exits when it
   sets a route:

       allow volte_imsm_93 self:netlink_route_socket nlmsg;
       allowxperm volte_imsm_93 self:netlink_route_socket nlmsg { 0x10-0x7a };

   KernelSU installs an `nlmsg` rule as an `ioctl` rule. Test it in the policy of
   the ROM, not with a root module, or fix KernelSU first.
4. **Is the ImsService the one for these daemons?** Look at an official tree of the
   same SoC and take its whole stack, with the versions pinned.
5. **Carrier.** `VOPS=0` means that the network does not offer it at this place.

**Do not** ship an app that switches VoLTE off and on after boot. It hides the
missing piece, and LineageOS does not accept it.

## Display and blur

- Blur is slow: `dumpsys SurfaceFlinger` shows display buffers without
  compression. The gralloc capabilities of the vendor need `AFBC_16X16`, the base
  that the allocator checks. Dropped frames went from 7.3 % to 2.4 %.
- Remove SurfaceFlinger properties that you cannot explain. Names change between
  Android versions, and an old one does nothing or harm.

## ADB or developer options vanish

First look whether a module does it on purpose. ReSuSFS has a script that runs
`settings put global adb_enabled 0`. Flashing through recovery still works then.

If the USB device is **not even listed** by the PC, that is another problem: cable,
port or the USB controller. Save the kernel log before you restart.

## Camera apps of other vendors

An app from another ROM asks for system services that yours does not have. Look for
`avc: denied { find }` with `default_android_service`: the service does not exist.
Separate this from errors of the vendor image, see "Night mode" in transsion.md.

A mode that shows no picture at all can also be a new check of Android: a session
that mixes surfaces is refused in `finalizeOutputConfigurations()`.

## SELinux on a new Android version

- Search the log for the domain, not for "denied" alone. Hundreds of harmless
  lines hide the one that matters.
- Test a rule in enforcing mode. Permissive proves nothing about the other rules
  that are missing.
