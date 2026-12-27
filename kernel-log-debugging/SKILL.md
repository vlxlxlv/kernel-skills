---
name: kernel-log-debugging
description: Find the cause of a bug in an Android phone kernel from the logs of a remote tester, and fix it without guessing. Use it whenever someone sends logcat, dmesg, pstore, console-ramoops, last_kmsg, a tombstone or a bugreport, or reports that a phone hangs at the logo, reboots, soft reboots, overheats, drains, lags, or that touch, SIM, 5G, WiFi, camera, audio, fingerprint, USB, ADB, a game or an app does not work on a custom or ported kernel. Also use it to tell testers which log to take and to write clear test instructions for them.
---

# From a tester's report to the cause

You cannot touch the phone, and each round costs the tester an hour and some
patience. So get the most out of each log, and send an image only for a cause
that you can show.

## Overview

```mermaid
flowchart TD
    A([Start]) --> B[/Input: report and log of the tester/]
    B --> C{Right build, phone, ROM, and complete?}
    C -- No --> D[/Output: ask for the right log/]
    D --> B
    C -- Yes --> E[logscan.sh: crashes, loops, missing files]
    E --> F[Find the first error]
    F --> G{Is it in the kernel-fixes skill?}
    G -- Yes --> H[Run the check of the recipe]
    G -- No --> I[Follow the chain: app, HAL, device node, driver]
    I --> J{Is the cause proven?}
    H --> J
    J -- No --> K[Compare with a log of the stock kernel]
    K --> F
    J -- Yes --> L[Fix it, test in QEMU]
    L --> M[/Output: image, steps and form for the tester/]
    M --> N{Fixed on the phone?}
    N -- No --> B
    N -- Yes --> O([End])
```

## 1. Check the log before you read it

Most wasted time comes from a log that is not what you think. Check each time:

- **Which build?** The `-g<hash>` in `Linux version` or `uname -a`. Testers send
  old logs by accident. Compare the MD5 with files that you already have.
- **Which phone and which ROM?** Fingerprint, Android version, slot. Several
  testers are often several problems. Do not mix them.
- **Is it complete?** Files of a few bytes, or "no devices found" in them, mean
  that the cable was out. Use what is there and ask for the rest.
- **Which boot?** A log after a restart shows the new boot. The crash is in
  pstore or in `LAST KMSG` of the bug report.

Then run the scanner. It takes seconds and shows loops, crashes and missing
files with their counts:

    scripts/logscan.sh <folder>     # unpack bugreport.zip into it first

Logs contain accounts, phone numbers and serial numbers. Keep them private and
leave such values out of reports and commit messages.

## 2. Name the failure exactly

| The user says | Find out | Because |
|---|---|---|
| "it reboots" | does the kernel uptime start at 0 again? | if not, Android restarted: look at `system_server`, not at the kernel log |
| "stuck at the logo" | is the kernel alive? pmsg and adb tell | alive means userspace or display |
| "it overheats" | which process uses the CPU, at which frequency? | often a loop, not the thermal driver |
| "SIM is gone" | always, or after a restart? is a card in it? | a restart of Android resets the modem |
| "touch is dead" | after boot only, or always? does screen off and on help? | firmware load or chip detection |
| "WiFi drops" | `local_gen` and the reason in `dumpsys wifi`. Does another device drop too? | the access point, the framework and the driver can all end it |
| "the app crashes" | is there a tombstone, or did lmkd kill it? | a kill for memory looks the same to the user |
| "it charges fast" or "slowly" | voltage and current over the whole time | the mode can change after some minutes |
| "video stutters" | which decoder, with which error? `dumpsys media.metrics` | a refused hardware decoder falls back without a message |
| "game does not log in" | does it close by itself? | a crash long before the login |

`bootreason=kernel_panic` is no proof. The bootloader may read it from a record
that only the stock kernel updates.

## 3. Use the best evidence there is

From strong to weak:

1. **The same phone and ROM with the stock kernel and with yours**, same steps.
   Compare the two logs. Ask for this early. It ends most discussions.
2. A phone or ROM where it works, with your kernel.
3. The stock kernel image: config, strings, tables, disassembly.
4. The old vendor source. It can differ from the stock binary.
5. Memory and forum posts.

When the user says that stock works, believe it and look in your kernel. Broken
app data, the ROM or the tester are the last explanation, not the first.

## 4. Walk back from the first error

- Look the symptom up in the `kernel-fixes` skill, if you have it.
- Find the **first** thing that went wrong, not the loudest. A crash that comes
  one line after "Could not open" is a result.
- Follow the chain down to the kernel: app, framework, HAL, device node or
  syscall, driver. Write down each link and the log line that proves it.
- If a HAL fails, find out what it expects: strings of the library, the struct
  and number of the ioctl in the old kernel, the file it opens.
- Ask of each theory: **what else would have to be visible if this is true?**
  Look for exactly that. Try to break the theory before you build it.

Mark each statement as proven (a log line or code shows it), likely, or a guess.
Tell the user which one it is. If a theory turns out wrong, say so plainly and
write down why, so that nobody tries it again.

**Two misses in a row on the same bug** mean that you do not understand it yet.
Stop building. Get the comparison from point 1, or a small read-only check
that decides between the theories without a flash.

### When the phone is on your desk

- Prove that the test ran: read the mode, screen and process back before you judge.
- Look at what came out. A saved file can be black, and a decoder that starts can be
  the one in software.
- Ask the running system, not the file: a property in a module, a policy rule or a
  config option may never have been used.
- Save the log **before** you restart. Pull it to the computer, the buffer is small.
- Take a second device as a control for WiFi, chargers and accounts.
- Do not touch the phone while somebody uses it, and put every setting back.
- Measure private pictures by numbers, or use your own test pictures.

## 5. Fix

- Restore the behaviour of the stock kernel, in the smallest way that fits the
  current kernel. Say so when a fix is a workaround.
- Look for the same mistake elsewhere: other entries of the table, other ioctls
  of the disabled driver, other files in the same directory.
- Reproduce the failure and test the fix in QEMU if it can run there
  (`kernel-qemu-test`).
- Put several proven fixes into one image. Do not add unproven ones without
  saying so, or the next log cannot tell what helped.

## 6. Send it to the tester

Copy `scripts/get-log.bat` along. Raise `VERSION` and the file name when you
change it, because testers keep the old one.

The message has, in the language of the tester and in short sentences:

1. what this build should fix, and that it is not tested on a phone yet
2. link and MD5
3. before you start: old `boot` image as a backup, no factory reset, a backup of
   the data if storage changed
4. how to flash, with the check of the slot
5. what to test, the important things first
6. how to get the log, also when it works, and what to do if it restarts
7. how to go back
8. a form to fill in, with "does it work on the stock kernel?"

Ask the user before you upload or publish anything.

## 7. Report to the user

Lead with the result. A table with problem, cause and state works well. Keep
"fixed", "fixed but not tested on a phone" and "cause unknown" apart, and say
what you need from whom. Do not promise that a build fixes everything.

[references/cases.md](references/cases.md) has worked examples, including the
wrong turns.
