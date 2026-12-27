# Skill kernel Android

Tiga skill untuk agent AI, dirangkum dari bringup kernel 6.18 di HP MediaTek/Transsion (MT6877, asalnya 4.19). Isinya ditulis dalam bahasa Inggris supaya agent apa pun membacanya sama.

| Skill | Dipakai untuk |
|---|---|
| [kernel-bringup](kernel-bringup/SKILL.md) | Port kernel baru ke HP lama: urutan kerja, jebakan yang umum, dan aturan commit gaya LineageOS |
| [kernel-qemu-test](kernel-qemu-test/SKILL.md) | Uji `Image` di QEMU sebelum masuk HP, lengkap dengan skripnya |
| [kernel-log-debugging](kernel-log-debugging/SKILL.md) | Mencari penyebab dari log tester, lalu membetulkannya tanpa menebak |

## Cara pasang

Salin ketiga folder ke tempat skill milik agent-nya:

| Agent | Folder |
|---|---|
| Claude Code, semua proyek | `~/.claude/skills/` |
| Claude Code, satu proyek | `.claude/skills/` |
| OpenCode | `~/.config/opencode/skills/` atau `.opencode/skills/` |
| Agent lain | suruh agent membaca `SKILL.md` yang cocok dulu |

## Cara pakai

Cukup minta seperti biasa, misalnya:

- "Port kernel 6.12 ke HP ini, kernel stock-nya 4.14"
- "Tes Image ini di QEMU dulu"
- "Ini log dari tester, touch-nya mati"

## Yang dibutuhkan

Skrip QEMU jalan di Linux atau WSL:

```bash
sudo apt install qemu-system-arm device-tree-compiler binutils-aarch64-linux-gnu cpio clang lld python3
```

`get-log.bat` jalan di Windows, satu folder dengan `adb.exe`.
