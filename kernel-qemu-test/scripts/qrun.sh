#!/bin/bash
# Boot an arm64 Image on QEMU virt and read the result out of guest RAM.
# Phone kernels usually have no driver for a QEMU console, so none is needed.
set -e
usage() { cat <<U
usage: qrun.sh -k Image -r ramdisk [options]
  -k FILE   uncompressed arm64 Image
  -r FILE   ramdisk (cpio, compressed with something the kernel supports)
  -o DIR    output directory (default ./qemu-out)
  -t SEC    how long to run before RAM is saved (default 45)
  -a TEXT   more kernel command line
  -d CMD    edit the device tree: CMD <in.dts> <out.dts>
  -M        back 0x10000000-0x1fffffff with RAM, for drivers that poke fixed
            MediaTek registers. Reads return what was written, nothing reacts.
  -w A=V    write the 32-bit value V to address A before the kernel starts
  -K        keep the RAM dump (as large as the guest RAM)
environment: SMP (4), MEM in MB (1536), CPU (cortex-a76)
U
exit 1; }
T=45 O=./qemu-out A= D= IO= POKE= KEEP=
while getopts k:r:o:t:a:d:Mw:K f; do case $f in
  k) K=$OPTARG;; r) R=$OPTARG;; o) O=$OPTARG;; t) T=$OPTARG;; a) A=$OPTARG;;
  d) D=$OPTARG;; M) IO=1;; w) POKE="$POKE $OPTARG";; K) KEEP=1;; *) usage;; esac; done
[ -f "$K" ] && [ -f "$R" ] || usage
HERE=$(cd "$(dirname "$0")" && pwd); K=$(realpath "$K"); R=$(realpath "$R")
mkdir -p "$O"; cd "$O"; SMP=${SMP:-4} MEM=${MEM:-1536}
[ "$(head -c 60 "$K" | tail -c 4)" = "ARMd" ] || { echo "$K is not an uncompressed arm64 Image" >&2; exit 1; }

# Everything has a fixed place: kernel, device tree, ramdisk, first instructions
KA=0x40200000 DA=0x4c000000 RA=0x4c200000; SA=$(printf '0x%x' $((0x40000000 + (MEM << 20) - 0x100000)))
RS=$(stat -c %s "$R"); [ $((RA + RS)) -lt $((SA)) ] || { echo "ramdisk does not fit, raise MEM" >&2; exit 1; }

Q="-machine virt,gic-version=3,virtualization=on -cpu ${CPU:-cortex-a76} -smp $SMP -m ${MEM}M -display none -nic none"
[ -z "$IO" ] || Q="$Q -object memory-backend-ram,id=io,size=256M -device ivshmem-plain,memdev=io,addr=1"
qemu-system-aarch64 ${Q/-machine virt/-machine dumpdtb=v.dtb,type=virt} >/dev/null 2>&1 || true
[ -s v.dtb ] || { echo "QEMU did not write its device tree" >&2; exit 1; }
dtc -q -I dtb -O dts -o v.dts v.dtb; cp v.dts m.dts; [ -z "$D" ] || $D v.dts m.dts
dtc -q -p 8192 -I dts -O dtb -o m.dtb m.dts
fdtput -t s m.dtb /chosen bootargs "loglevel=8 printk.devkmsg=on panic=0 $A"
fdtput -t x m.dtb /chosen linux,initrd-start ${RA#0x}
fdtput -t x m.dtb /chosen linux,initrd-end $(printf '%x' $((RA + RS)))

{ echo '.globl _start'; echo '_start:'
  if [ -n "$IO" ]; then # BAR2 of the shared memory device, through the PCI config space
    printf 'ldr x5,=0x4010008000\nldr w6,=0x1000000c\nstr w6,[x5,#0x18]\nstr wzr,[x5,#0x1c]\nmov w6,#2\nstrh w6,[x5,#4]\ndsb sy\n'; fi
  for p in $POKE; do printf 'ldr x5,=%s\nldr w6,=%s\nstr w6,[x5]\ndsb sy\n' "${p%%=*}" "${p#*=}"; done
  printf 'ldr x0,=%s\nmov x1,xzr\nmov x2,xzr\nmov x3,xzr\nldr x4,=%s\nbr x4\n' $DA $KA; } > stub.S
AS=$(command -v aarch64-linux-gnu-as || command -v as); $AS stub.S -o stub.o; ${AS%as}objcopy -O binary stub.o stub.bin

rm -f ram mon
timeout -k 5 $((T + 60)) qemu-system-aarch64 $Q -dtb m.dtb -serial null -monitor unix:mon,server,nowait -no-reboot \
  -device loader,file="$K",addr=$KA,force-raw=on -device loader,file=m.dtb,addr=$DA,force-raw=on \
  -device loader,file="$R",addr=$RA,force-raw=on -device loader,file=stub.bin,addr=$SA,force-raw=on \
  -device loader,addr=$SA,cpu-num=0 > qemu.txt 2>&1 < /dev/null &
P=$!; trap 'kill $P 2>/dev/null || true' EXIT
python3 -I - "$T" "$MEM" <<'P'
import os, socket, sys, time
sec, mem = int(sys.argv[1]), int(sys.argv[2])
for _ in range(100):
    try:
        s = socket.socket(socket.AF_UNIX); s.connect('mon'); break
    except OSError: time.sleep(.1)
else: sys.exit('QEMU did not start, see qemu.txt')
def cmd(c, t):
    s.sendall((c + '\n').encode()); r = b''; end = time.time() + t; s.settimeout(1)
    while time.time() < end and not r.rstrip().endswith(b'(qemu)'):
        try: b = s.recv(65536)
        except socket.timeout: continue
        except OSError: break
        if not b: break
        r += b
    return r.decode(errors='replace')
cmd('', 3)
end = time.time() + sec
while time.time() < end:
    time.sleep(1)
    # The answer can come in pieces, so only a clear "stopped" ends the wait
    if any(x in cmd('info status', 2) for x in ('paused', 'shutdown', 'error')): break
ran = sec - max(end - time.time(), 0)
regs = cmd('info registers -a', 10)
print('ran for %d of %d seconds, stopped at' % (ran, sec), *sorted({l.split()[0] for l in regs.splitlines() if 'PC=' in l}))
cmd('stop', 5); cmd('pmemsave 0x40000000 0x%x "%s/ram"' % (mem << 20, os.getcwd()), 60)
try: s.sendall(b'quit\n')
except OSError: pass
P
wait $P || true; trap - EXIT
python3 -I "$HERE/klog.py" ram > klog.txt || true
echo "== test output"; grep -a '^KT: ' klog.txt | cut -c5- || echo "(none: the test did not start or wrote nothing)"
echo "== kernel faults"; grep -aE 'cut here|Unable to handle|Internal error|Kernel panic|WARNING: (CPU|C)|BUG: |hung_task|soft lockup|rcu: INFO' klog.txt | grep -av '^KT: ' || echo "(none)"
echo "kernel log: $PWD/klog.txt ($(wc -l < klog.txt) lines)"; [ -n "$KEEP" ] || rm -f ram
