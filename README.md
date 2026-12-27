# Android kernel skills

Skills for AI agents that port, test and repair Android kernels. They come from two
real ports of Linux 6.18 to MediaTek/Transsion phones: MT6877 with a vendor image for
4.19, and MT6789 with GKI modules and vendor blobs for 5.10. An agent reads the skill that fits and follows its steps, also
for other devices.

## What is the goal?

To get from "stock kernel of an old phone" to "new kernel that people can use",
without guessing and without wasting the time of testers.

```mermaid
flowchart TD
    A([Start]) --> B[/Input: a phone and its stock kernel/]
    B --> C[Port the new kernel<br/><b>kernel-bringup</b>]
    C --> D[Apply the known fixes<br/><b>kernel-fixes</b>]
    D --> E[Boot it without the phone<br/><b>kernel-qemu-test</b>]
    E --> F{Passed?}
    F -- No --> D
    F -- Yes --> G[/Output: image for a tester/]
    G --> H{Does everything work on the phone?}
    H -- No --> I[/Input: log of the tester/]
    I --> J[Find the cause<br/><b>kernel-log-debugging</b>]
    J --> D
    H -- Yes --> K([End])
```

| Shape | Meaning |
|---|---|
| rounded | start or end |
| slanted | input or output |
| box | work to do |
| diamond | a question, follow the arrow of the answer |

## The skills

| Skill | Answers |
|---|---|
| [kernel-bringup](kernel-bringup/SKILL.md) | In which order do I port a kernel, and what goes wrong? |
| [kernel-fixes](kernel-fixes/SKILL.md) | Is this problem known? What are the steps, and is there a patch? |
| [kernel-qemu-test](kernel-qemu-test/SKILL.md) | Does this `Image` boot, and does the fix work, without a phone? |
| [kernel-log-debugging](kernel-log-debugging/SKILL.md) | What does this log say, and what do I tell the tester? |

## Start here

| You have | Go to |
|---|---|
| a new device | [Apply this to another device](kernel-fixes/references/new-device.md) |
| build errors on 6.x | [Vendor code on Linux 6.18](kernel-fixes/references/linux-6.18.md) |
| a MediaTek phone with a bug | [MediaTek recipes](kernel-fixes/references/mediatek.md) |
| an Infinix, Tecno or itel phone | [Transsion recipes](kernel-fixes/references/transsion.md) |
| apps that close, no VoLTE, slow blur | [When the kernel is not the cause](kernel-fixes/references/rom-side.md) |
| a new LTS release or compiler | [Update a port](kernel-bringup/references/updating.md) |
| a log from a tester | [kernel-log-debugging](kernel-log-debugging/SKILL.md) |

A quick look at any kernel tree:

```bash
kernel-fixes/scripts/check-tree.sh -o out path/to/kernel
```

## Install

```bash
git clone https://github.com/vlxlxlv/kernel-skills
```

Copy the four `kernel-*` folders to the skills folder of your agent:

| Agent | Folder |
|---|---|
| Claude Code, all projects | `~/.claude/skills/` |
| Claude Code, one project | `.claude/skills/` |
| OpenCode | `~/.config/opencode/skills/` or `.opencode/skills/` |
| any other agent | tell it to read this README first |

Then ask as usual, for example "Port 6.12 to this phone, stock is 4.14", "Test this
Image in QEMU first" or "Here is a log, touch is dead".

## Requirements

The scripts run on Linux or WSL:

```bash
sudo apt install qemu-system-arm device-tree-compiler binutils-aarch64-linux-gnu cpio clang lld python3
```

`get-log.bat` runs on Windows, next to `adb.exe`.

## Good to know

- Each recipe says how sure it is: tested on a phone, in QEMU, or only built.
- Voltages, GPIOs, panel timings and chip IDs belong to one device. Take them from
  the stock files of yours.
- The files in `kernel-fixes/patches/` are kernel code under GPL-2.0, with their
  original authors.
