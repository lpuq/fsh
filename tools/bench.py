#!/usr/bin/env python3
"""Measure time-to-prompt for interactive shells in a real pty.

Usage: bench.py [-n RUNS] [--marker REGEX] -- CMD [ARGS...]

Spawns CMD in a pseudo-terminal, answers the terminal queries a real
emulator would (DA1, cursor position), and records how long it takes
until the prompt marker appears. Default marker is OSC 133;A (emitted by
fish >= 4 and by fsh), falling back to a trailing '> ' / '# '.
"""
import os, pty, re, select, signal, statistics, sys, time

def once(cmd, marker, timeout=5.0):
    pid, fd = pty.fork()
    if pid == 0:
        os.environ.setdefault("TERM", "xterm-256color")
        os.execvp(cmd[0], cmd)
    t0 = time.perf_counter()
    buf = b""
    try:
        while True:
            left = timeout - (time.perf_counter() - t0)
            if left <= 0:
                return None, buf
            r, _, _ = select.select([fd], [], [], left)
            if not r:
                continue
            try:
                chunk = os.read(fd, 65536)
            except OSError:
                return None, buf
            buf += chunk
            if b"\x1b[c" in chunk or b"\x1b[0c" in chunk:
                os.write(fd, b"\x1b[?62;22c")
            if b"\x1b[6n" in chunk:
                os.write(fd, b"\x1b[1;1R")
            if marker.search(buf):
                return (time.perf_counter() - t0) * 1000, buf
    finally:
        os.kill(pid, signal.SIGKILL)
        os.waitpid(pid, 0)
        os.close(fd)

def main():
    args = sys.argv[1:]
    n, marker = 20, rb"\x1b\]133;A|[>#] (\x1b\[[0-9;]*[mK])*$"
    while args and args[0] != "--":
        if args[0] == "-n": n = int(args[1]); args = args[2:]
        elif args[0] == "--marker": marker = args[1].encode(); args = args[2:]
        elif args[0] == "--dump":
            t, buf = once(args[2:] if args[1] == "--" else args[1:], re.compile(marker))
            print(t); print(repr(buf)); return
        else: break
    cmd = args[1:] if args and args[0] == "--" else args
    rx = re.compile(marker)
    once(cmd, rx)  # warm caches
    ts = [t for t, _ in (once(cmd, rx) for _ in range(n)) if t is not None]
    if not ts:
        print("no prompt detected"); sys.exit(1)
    print(f"{' '.join(cmd)[:60]:60s} median {statistics.median(ts):6.1f} ms  min {min(ts):6.1f} ms  ({len(ts)}/{n})")

main()
