/*
 * kt.c: tools for a test ramdisk, without a libc.
 *
 *   as init (PID 1)            mount /proc, /sys and /dev, write to the kernel
 *                              log, then run /test.sh or, without one, wait
 *   kt log                     copy stdin to the kernel log with "KT: "
 *   kt as UID GID PROG ARGS    run a program as an app
 *   kt blocks FILE CMD [CMD]   does this ioctl sleep, or return at once?
 *   kt stress DIR              create, write, rename, read and delete, 4 tasks
 *
 * clang --target=aarch64-linux-gnu -O1 -static -nostdlib -ffreestanding \
 *       -fno-builtin -fno-stack-protector -fuse-ld=lld -o kt kt.c
 */
typedef long l;
enum { MKDIRAT = 34, UNLINKAT = 35, MOUNT = 40, DUP3 = 24, IOCTL = 29,
       OPENAT = 56, CLOSE = 57, READ = 63, WRITE = 64, PPOLL = 73,
       EXIT = 94, NANOSLEEP = 101, KILL = 129, SETRESUID = 147,
       SETRESGID = 149, SETGROUPS = 159, GETPID = 172, CLONE = 220,
       EXECVE = 221, WAIT4 = 260, RENAMEAT2 = 276 };
#define CWD (-100)

static l sys(l n, l a, l b, l c, l d, l e)
{
	register l x8 __asm__("x8") = n, x0 __asm__("x0") = a;
	register l x1 __asm__("x1") = b, x2 __asm__("x2") = c;
	register l x3 __asm__("x3") = d, x4 __asm__("x4") = e;

	__asm__ volatile("svc 0" : "+r"(x0) : "r"(x8), "r"(x1), "r"(x2),
			 "r"(x3), "r"(x4) : "memory");
	return x0;
}

static l len(const char *s) { l n = 0; while (s[n]) n++; return n; }
static int same(const char *a, const char *b)
{
	while (*a && *a == *b) a++, b++;
	return *a == *b;
}

/* One line is one record of the kernel log, so collect it first */
static char line[512];
static l used;
static void flush(void) { sys(WRITE, 1, (l)line, used, 0, 0); used = 0; }
static void put(const char *s) { while (*s && used < 500) line[used++] = *s++; }
static void num(l v)
{
	char b[24]; int i = 23; unsigned long n = v < 0 ? -v : v;

	b[i] = 0;
	do b[--i] = '0' + n % 10; while (n /= 10);
	if (v < 0) b[--i] = '-';
	put(b + i);
}
static void end(void) { put("\n"); flush(); }

static l parse(const char *s)
{
	l r = 0; int base = 10;

	if (s[0] == '0' && s[1] == 'x') base = 16, s += 2;
	for (; *s; s++)
		r = r * base + (*s <= '9' ? *s - '0' : (*s | 32) - 'a' + 10);
	return r;
}

static l fork(void) { return sys(CLONE, 17, 0, 0, 0, 0); }
static void sleep(l s) { l t[2] = { s, 0 }; sys(NANOSLEEP, (l)t, 0, 0, 0, 0); }
static char *join(char *d, const char *a) { while (*a) *d++ = *a++; *d = 0; return d; }

static void init(char **env)
{
	static char *sh[] = { "/system/bin/sh", "/bin/sh", "/bin/busybox", 0 };
	static char *busybox[] = { "sh", "/test.sh", 0 };
	l k; int i;

	sys(MKDIRAT, CWD, (l)"/proc", 0755, 0, 0);
	sys(MKDIRAT, CWD, (l)"/sys", 0755, 0, 0);
	sys(MKDIRAT, CWD, (l)"/dev", 0755, 0, 0);
	/* Packed programs (UPX) need /proc before they can start */
	sys(MOUNT, (l)"proc", (l)"/proc", (l)"proc", 0, 0);
	sys(MOUNT, (l)"sys", (l)"/sys", (l)"sysfs", 0, 0);
	sys(MOUNT, (l)"dev", (l)"/dev", (l)"devtmpfs", 0, 0);
	k = sys(OPENAT, CWD, (l)"/dev/kmsg", 1, 0, 0);
	sys(DUP3, k, 1, 0, 0, 0);
	sys(DUP3, k, 2, 0, 0, 0);
	k = sys(OPENAT, CWD, (l)"/dev/null", 0, 0, 0);
	sys(DUP3, k, 0, 0, 0, 0);
	put("KT: init started"); end();
	if (!fork()) {
		for (i = 0; sh[i]; i++) {
			char *a[] = { sh[i], "/test.sh", 0 };

			sys(EXECVE, (l)sh[i], (l)(i == 2 ? busybox : a), (l)env, 0, 0);
		}
		put("KT: no shell could run /test.sh"); end();
		sys(EXIT, 1, 0, 0, 0, 0);
	}
	for (;;)
		if (sys(WAIT4, -1, 0, 0, 0, 0) < 0)
			sleep(1);
}

static void copy_to_log(void)
{
	char c;

	put("KT: ");
	while (sys(READ, 0, (l)&c, 1, 0, 0) == 1) {
		if (c == '\n' || used > 400) { end(); put("KT: "); }
		if (c >= ' ') line[used++] = c;
	}
	if (used > 4) end();
}

static void blocks(const char *file, char **cmd)
{
	l f = sys(OPENAT, CWD, (l)file, 0, 0, 0);

	if (f < 0) { put("open "); put(file); put(": "); num(f); end(); return; }
	for (; *cmd; cmd++) {
		l buf[64] = { 0 }, pid = fork(), r;

		if (!pid) {
			r = sys(IOCTL, f, parse(*cmd), (l)buf, 0, 0);
			sys(EXIT, r < 0 ? 1 : 0, 0, 0, 0, 0);
		}
		sleep(2);
		r = sys(WAIT4, pid, 0, 1, 0, 0);
		put(*cmd); put(r ? " returned at once" : " waits");
		if (!r) {
			/* It must not be stuck either */
			sys(KILL, pid, 9, 0, 0, 0);
			sleep(1);
			put(sys(WAIT4, pid, 0, 1, 0, 0) == pid ? ", can be killed" :
								 ", can NOT be killed");
		}
		end();
	}
}

static l stress_one(const char *dir, int k)
{
	char a[256], b[256], buf[4]; l j, f, r;

	for (j = 0; j < 1500; j++) {
		char *e = join(a, dir);

		e = join(e, "/kt-a"); *e++ = '0' + k; *e = 0;
		e = join(b, dir);
		e = join(e, "/kt-b"); *e++ = '0' + k; *e = 0;
		f = sys(OPENAT, CWD, (l)a, 0102, 0600, 0);
		if (f < 0) return f;
		buf[0] = 'A' + k; buf[1] = j;
		if (sys(WRITE, f, (l)buf, 2, 0, 0) != 2) return -1001;
		sys(CLOSE, f, 0, 0, 0, 0);
		r = sys(RENAMEAT2, CWD, (l)a, CWD, (l)b, 0);
		if (r < 0) return r;
		f = sys(OPENAT, CWD, (l)b, 0, 0, 0);
		if (f < 0) return f;
		buf[0] = 0;
		if (sys(READ, f, (l)buf, 2, 0, 0) != 2 || buf[0] != 'A' + k ||
		    buf[1] != (char)j) return -1002;
		sys(CLOSE, f, 0, 0, 0, 0);
		r = sys(UNLINKAT, CWD, (l)b, 0, 0, 0);
		if (r < 0) return r;
	}
	return 0;
}

static void stress(const char *dir)
{
	l k, r; int st, bad = 0;

	for (k = 0; k < 4; k++)
		if (!fork()) {
			r = stress_one(dir, k);
			if (r) { put("task "); num(k); put(" failed: "); num(r); end(); }
			sys(EXIT, !!r, 0, 0, 0, 0);
		}
	for (k = 0; k < 4; k++) { st = 0; sys(WAIT4, -1, (l)&st, 0, 0, 0); bad += !!st; }
	put("stress: 4 tasks, "); num(bad); put(" failed"); end();
}

__attribute__((used)) int kt(l *sp)
{
	l c = sp[0]; char **v = (char **)(sp + 1), **env = v + c + 1;

	if (sys(GETPID, 0, 0, 0, 0, 0) == 1) init(env);
	if (c == 2 && same(v[1], "log")) { copy_to_log(); return 0; }
	if (c > 4 && same(v[1], "as")) {
		int g = parse(v[3]); l u = parse(v[2]);

		sys(SETGROUPS, 1, (l)&g, 0, 0, 0);
		sys(SETRESGID, g, g, g, 0, 0);
		sys(SETRESUID, u, u, u, 0, 0);
		c = sys(EXECVE, (l)v[4], (l)(v + 4), (l)env, 0, 0);
		put("exec "); put(v[4]); put(": "); num(c); end();
		return 1;
	}
	if (c > 3 && same(v[1], "blocks")) { blocks(v[2], v + 3); return 0; }
	if (c == 3 && same(v[1], "stress")) { stress(v[2]); return 0; }
	put("usage: kt log | as UID GID PROG | blocks FILE CMD | stress DIR"); end();
	return 2;
}
__asm__(".globl _start\n_start: mov x0, sp\nbl kt\nmov x8, #94\nsvc 0\n");
