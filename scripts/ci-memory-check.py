#!/usr/bin/env python3
"""Resident memory of a running process on Linux, from /proc (no ps needed).

Samples the process resident set (statm's resident pages times the page size)
over a window and prints the peak, the last sample and the median.

Usage: ci-memory-check.py <pid> [--seconds N] [--interval S] [--max-rss-mb M]

With --max-rss-mb, exits 1 when any sample is above M MiB. Std-only; run with -I.
"""

import argparse
import os
import statistics
import sys
import time


def page_size():
    return os.sysconf("SC_PAGESIZE")


def read_rss_bytes(pid):
    """Resident bytes of pid, or None when it cannot be read."""
    try:
        with open(f"/proc/{pid}/statm", encoding="utf-8", errors="replace") as f:
            statm = f.read()
    except OSError:
        return None
    fields = statm.split()
    if len(fields) < 2:
        return None
    try:
        return int(fields[1]) * page_size()
    except ValueError:
        return None


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("pid", type=int)
    parser.add_argument("--seconds", type=float, default=10.0)
    parser.add_argument("--interval", type=float, default=0.5)
    parser.add_argument("--max-rss-mb", type=float, default=None)
    args = parser.parse_args()

    if read_rss_bytes(args.pid) is None:
        print(f"memory check: process {args.pid} not found", file=sys.stderr)
        return 1

    samples = []
    start = time.monotonic()
    while True:
        rss = read_rss_bytes(args.pid)
        if rss is None:
            print(f"memory check: process {args.pid} exited during the window", file=sys.stderr)
            return 1
        samples.append(rss)
        if time.monotonic() - start >= args.seconds:
            break
        time.sleep(args.interval)

    mib = 1024 * 1024
    peak = max(samples)
    last = samples[-1]
    median = statistics.median(samples)
    print(
        f"resident over {len(samples)} samples: peak {peak / mib:.1f} MiB, "
        f"last {last / mib:.1f} MiB, median {median / mib:.1f} MiB"
    )

    if args.max_rss_mb is not None and peak / mib > args.max_rss_mb:
        print(f"FAIL resident memory: peak {peak / mib:.1f} MiB, limit {args.max_rss_mb:g} MiB")
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
