#!/usr/bin/env python3
import argparse
import csv
import ctypes
from datetime import datetime, timezone
import io
import json
import os
from pathlib import Path
import re
import signal
import subprocess
import sys
import time


class RUsage(ctypes.Structure):
    _fields_ = [("uuid", ctypes.c_uint8 * 16)] + [
        (name, ctypes.c_uint64) for name in """
        user_time system_time pkg_idle_wkups interrupt_wkups pageins wired_size
        resident_size phys_footprint proc_start_abstime proc_exit_abstime
        child_user_time child_system_time child_pkg_idle_wkups child_interrupt_wkups
        child_pageins child_elapsed_abstime diskio_bytesread diskio_byteswritten
        cpu_time_qos_default cpu_time_qos_maintenance cpu_time_qos_background
        cpu_time_qos_utility cpu_time_qos_legacy cpu_time_qos_user_initiated
        cpu_time_qos_user_interactive billed_system_time serviced_system_time
        logical_writes lifetime_max_phys_footprint instructions cycles billed_energy
        serviced_energy interval_max_phys_footprint runnable_time
        """.split()
    ]


class TaskInfo(ctypes.Structure):
    _fields_ = [
        (name, ctypes.c_uint64) for name in
        "virtual_size resident_size total_user total_system threads_user threads_system".split()
    ] + [
        (name, ctypes.c_int32) for name in """
        policy faults pageins cow_faults messages_sent messages_received syscalls_mach
        syscalls_unix csw threadnum numrunning priority
        """.split()
    ]


class Timebase(ctypes.Structure):
    _fields_ = [("numer", ctypes.c_uint32), ("denom", ctypes.c_uint32)]


USAGE_FIELDS = {
    "start_abstime": "proc_start_abstime",
    "resident_bytes": "resident_size",
    "footprint_bytes": "phys_footprint",
    "peak_footprint_bytes": "lifetime_max_phys_footprint",
    "wired_bytes": "wired_size",
    "disk_read_bytes": "diskio_bytesread",
    "disk_write_bytes": "diskio_byteswritten",
    "logical_writes": "logical_writes",
    "pageins": "pageins",
    "idle_wakeups": "pkg_idle_wkups",
    "interrupt_wakeups": "interrupt_wkups",
    "instructions": "instructions",
    "cycles": "cycles",
}
TASK_FIELDS = {
    "virtual_bytes": "virtual_size",
    "threads": "threadnum",
    "running_threads": "numrunning",
    "priority": "priority",
    "page_faults": "faults",
    "cow_faults": "cow_faults",
    "ipc_messages_sent": "messages_sent",
    "ipc_messages_received": "messages_received",
    "mach_syscalls": "syscalls_mach",
    "unix_syscalls": "syscalls_unix",
    "context_switches": "csw",
}
TOTAL_FIELDS = """
cpu_percent resident_bytes footprint_bytes wired_bytes virtual_bytes threads
running_threads disk_read_bytes_per_second disk_write_bytes_per_second
network_in_bytes_per_second network_out_bytes_per_second cycles_delta instructions_delta
""".split()


class NativeMetrics:
    def __init__(self):
        self.lib = ctypes.CDLL("/usr/lib/libproc.dylib", use_errno=True)
        self.lib.proc_pid_rusage.argtypes = [ctypes.c_int, ctypes.c_int, ctypes.c_void_p]
        self.lib.proc_pid_rusage.restype = ctypes.c_int
        self.lib.proc_pidinfo.argtypes = [
            ctypes.c_int, ctypes.c_int, ctypes.c_uint64, ctypes.c_void_p, ctypes.c_int,
        ]
        self.lib.proc_pidinfo.restype = ctypes.c_int
        system = ctypes.CDLL("/usr/lib/libSystem.B.dylib")
        system.mach_timebase_info.argtypes = [ctypes.POINTER(Timebase)]
        system.mach_timebase_info.restype = ctypes.c_int
        timebase = Timebase()
        if system.mach_timebase_info(ctypes.byref(timebase)) != 0 or timebase.denom == 0:
            raise RuntimeError("mach_timebase_info failed")
        # libproc CPU times use Mach ticks, including on Apple silicon (not nanoseconds).
        self.tick_seconds = timebase.numer / timebase.denom / 1_000_000_000

    def read(self, pid):
        result = {field: None for field in (*USAGE_FIELDS, *TASK_FIELDS)}
        result.update(cpu_user_seconds=None, cpu_system_seconds=None, errors=[])
        usage = RUsage()
        if self.lib.proc_pid_rusage(pid, 4, ctypes.byref(usage)) == 0:
            result.update({key: getattr(usage, field) for key, field in USAGE_FIELDS.items()})
            result["cpu_user_seconds"] = usage.user_time * self.tick_seconds
            result["cpu_system_seconds"] = usage.system_time * self.tick_seconds
            if usage.instructions == 0:
                result["instructions"] = result["cycles"] = None
        else:
            result["errors"].append(f"proc_pid_rusage: {os.strerror(ctypes.get_errno())}")
        task = TaskInfo()
        if self.lib.proc_pidinfo(pid, 4, 0, ctypes.byref(task), ctypes.sizeof(task)) == ctypes.sizeof(task):
            result.update({key: getattr(task, field) for key, field in TASK_FIELDS.items()})
        else:
            result["errors"].append("proc_pidinfo: process exited, access denied or incomplete task info")
        result["sampled_at"] = time.monotonic()
        return result


def process_table():
    completed = subprocess.run(
        ["/bin/ps", "-axo", "pid=,ppid=,comm="],
        capture_output=True, text=True, check=True, timeout=5,
    )
    return {
        int(pid): {"pid": int(pid), "ppid": int(parent), "executable": executable}
        for line in completed.stdout.splitlines()
        for pid, parent, executable in [line.strip().split(None, 2)]
    }


def select_processes(table, variant, pid=None):
    selected = {}
    for identifier, process in table.items():
        match = re.search(r"/(zisla(?:-debug)?)\.app/Contents/MacOS/zisla(?:-debug)?$", process["executable"])
        build = "debug" if match and match[1] == "zisla-debug" else "release"
        if (identifier == pid if pid is not None else match and variant in ("all", build)):
            selected[identifier] = dict(process, root_pid=identifier, variant=build if match else "pid")
    pending = list(selected)
    children = {}
    for process in table.values():
        children.setdefault(process["ppid"], []).append(process)
    while pending:
        parent = selected[pending.pop()]
        for child in children.get(parent["pid"], []):
            if child["pid"] not in selected:
                selected[child["pid"]] = dict(child, root_pid=parent["root_pid"], variant=parent["variant"])
                pending.append(child["pid"])
    return selected


def parse_network(output):
    frames = []
    for row in csv.reader(io.StringIO(output)):
        if "bytes_in" in row and "bytes_out" in row:
            columns = {name: index for index, name in enumerate(row)}
            frames.append({})
        elif row and row[0] and frames:
            identifier = int(row[0].rsplit(".", 1)[1])
            frames[-1][identifier] = {
                "network_in_bytes_delta": int(row[columns["bytes_in"]]),
                "network_out_bytes_delta": int(row[columns["bytes_out"]]),
            }
    if len(frames) != 2:
        raise ValueError("nettop did not return two samples")
    return frames[-1]


def network_sample(pids, interval):
    command = ["/usr/bin/nettop", "-P", "-L", "2", "-s", str(interval), "-n", "-x", "-d", "-J", "bytes_in,bytes_out"]
    for pid in sorted(pids):
        command.extend(["-p", str(pid)])
    try:
        completed = subprocess.run(command, capture_output=True, text=True, check=True, timeout=interval + 5)
        return parse_network(completed.stdout), None
    except (OSError, subprocess.SubprocessError, ValueError, IndexError, csv.Error) as error:
        return {}, f"nettop: {error}"


def process_sample(process, before, after, network, network_interval):
    seconds = after["sampled_at"] - before["sampled_at"]
    same_process = after["start_abstime"] is not None and after["start_abstime"] == before["start_abstime"]
    result = dict(process, **{
        key: value if same_process else None
        for key, value in after.items() if key not in ("sampled_at", "errors")
    })
    result["errors"] = before["errors"] + after["errors"]

    def delta(field):
        previous, current = before.get(field), after.get(field)
        if same_process and seconds > 0 and previous is not None and current is not None and current >= previous:
            return current - previous
        return None

    result["sample_seconds"] = seconds
    user, system = delta("cpu_user_seconds"), delta("cpu_system_seconds")
    result["cpu_percent"] = (user + system) / seconds * 100 if user is not None and system is not None else None
    for direction in ("read", "write"):
        value = delta(f"disk_{direction}_bytes")
        result[f"disk_{direction}_bytes_per_second"] = value / seconds if value is not None else None
    result["cycles_delta"] = delta("cycles")
    result["instructions_delta"] = delta("instructions")
    result["cpi"] = result["cycles_delta"] / result["instructions_delta"] if result["instructions_delta"] and result["cycles_delta"] is not None else None
    for direction in ("in", "out"):
        value = network.get(f"network_{direction}_bytes_delta") if same_process else None
        result[f"network_{direction}_bytes_delta"] = value
        result[f"network_{direction}_bytes_per_second"] = value / network_interval if value is not None else None
    if not network:
        result["errors"].append("nettop: no process row; network metrics unavailable")
    if not same_process:
        result["errors"].append("process identity changed or unavailable; metrics unavailable")
    return result


def totals(processes):
    result = {}
    for field in TOTAL_FIELDS:
        values = [process.get(field) for process in processes]
        result[field] = sum(values) if values and all(value is not None for value in values) else None
    result["cpi"] = result["cycles_delta"] / result["instructions_delta"] if result["instructions_delta"] and result["cycles_delta"] is not None else None
    return result


def monitor(options, output, native):
    target_pid = options.pid
    output.write(json.dumps({
        "type": "metadata", "schema_version": 1,
        "variant": "pid" if target_pid is not None else options.variant, "pid": target_pid,
        "interval_seconds": options.interval, "cpu_count": os.cpu_count(),
        "total_fields": [*TOTAL_FIELDS, "cpi"],
        "sources": {"process": "libproc RUSAGE_INFO_V4 / PROC_PIDTASKINFO", "network": "nettop TCP+UDP process deltas"},
        "units": "bytes, seconds, bytes/second; CPU 100% = one logical core; CPI = interval cycles/instructions",
        "limitations": "null means unavailable; hardware counters depend on macOS/hardware; network needs a nettop row; descendants are discovered at each interval; detached/XPC services and processes exiting between samples are not attributed; GPU/FPS and power in watts are not exposed by these APIs",
    }, ensure_ascii=False) + "\n")
    output.flush()
    count = 0
    target_start = None
    while options.samples is None or count < options.samples:
        started = time.monotonic()
        selected = select_processes(process_table(), options.variant, target_pid)
        before = {}
        if target_pid is not None:
            if target_pid in selected:
                before[target_pid] = native.read(target_pid)
            current_start = before.get(target_pid, {}).get("start_abstime")
            if current_start is None or (target_start is not None and current_start != target_start):
                message = f"PID {target_pid} is absent, unreadable, or has changed"
                if target_start is None:
                    raise RuntimeError(message)
                print(f"{message}; recording stopped.", file=sys.stderr)
                break
            target_start = current_start
        before.update((pid, native.read(pid)) for pid in selected if pid != target_pid)
        network, error = network_sample(selected, options.interval) if selected else ({}, None)
        time.sleep(max(0, options.interval - (time.monotonic() - started)))
        processes = [
            process_sample(process, before[pid], native.read(pid), network.get(pid, {}), options.interval)
            for pid, process in sorted(selected.items())
        ]
        output.write(json.dumps({
            "type": "sample", "timestamp": datetime.now(timezone.utc).isoformat(),
            "state": "running" if selected else "waiting", "process_count": len(processes),
            "processes": processes, "totals": totals(processes), "errors": [error] if error else [],
        }, ensure_ascii=False, allow_nan=False) + "\n")
        output.flush()
        count += 1


def positive_integer(value):
    number = int(value)
    if number <= 0:
        raise argparse.ArgumentTypeError("must be a positive integer")
    return number


def main(argv=None):
    parser = argparse.ArgumentParser(description="Record macOS zisla process-tree performance to a new JSONL file. Requires Python 3; Ctrl+C stops recording.")
    parser.add_argument("--output", required=True, type=Path, help="new output file; parent directories are created; existing files are never overwritten")
    selection = parser.add_mutually_exclusive_group()
    selection.add_argument("--variant", choices=("all", "debug", "release"), default="all", help="app bundle to discover (default: both)")
    selection.add_argument("--pid", type=positive_integer, help="track this running process and descendants until the process exits or changes")
    parser.add_argument("--interval", type=positive_integer, default=1, help="sampling window in seconds (default: 1)")
    parser.add_argument("--samples", type=positive_integer, help="stop after this many sampling windows (default: until interrupted)")
    options = parser.parse_args(argv)
    if sys.platform != "darwin":
        parser.error("this script requires macOS")

    def stop_recording(signum, frame):
        raise KeyboardInterrupt

    previous_handler = signal.signal(signal.SIGTERM, stop_recording)
    try:
        native = NativeMetrics()
        options.output.parent.mkdir(parents=True, exist_ok=True)
        descriptor = os.open(options.output, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)
        with os.fdopen(descriptor, "w", encoding="utf-8") as output:
            print(f"Recording to {options.output}; Ctrl+C stops.", file=sys.stderr)
            try:
                monitor(options, output, native)
            except KeyboardInterrupt:
                print("Recording stopped.", file=sys.stderr)
    except (OSError, RuntimeError, subprocess.SubprocessError) as error:
        print(f"error: {error}", file=sys.stderr)
        return 1
    finally:
        signal.signal(signal.SIGTERM, previous_handler)
    return 0


if __name__ == "__main__":
    sys.exit(main())
