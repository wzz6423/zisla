import argparse
import ctypes
import errno
import importlib.util
import io
import json
import os
from pathlib import Path
import random
import signal
import subprocess
import sys
import tempfile
import time
import unittest
from unittest.mock import patch


SCRIPT = Path(__file__).resolve().parents[2] / "Scripts/monitor-performance.py"
SPEC = importlib.util.spec_from_file_location("performance_monitor", SCRIPT)
monitor = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(monitor)


def process(pid, parent, executable):
    return {"pid": pid, "ppid": parent, "executable": executable}


def metrics(start=100, sampled_at=1.0, **values):
    result = {field: 0 for field in (*monitor.USAGE_FIELDS, *monitor.TASK_FIELDS)}
    result.update(start_abstime=start, sampled_at=sampled_at, cpu_user_seconds=0.0,
                  cpu_system_seconds=0.0, errors=[])
    result.update(values)
    return result


class PerformanceMonitorTests(unittest.TestCase):
    def test_discovery_separates_variants_and_finds_nested_helpers(self):
        table = {
            10: process(10, 1, "/tmp/path with spaces/zisla-debug.app/Contents/MacOS/zisla"),
            20: process(20, 1, "/Applications/zisla.app/Contents/MacOS/zisla"),
            11: process(11, 10, "/usr/bin/perl"),
            12: process(12, 11, "/tmp/helper"),
            30: process(30, 1, "/tmp/not-zisla.app/Contents/MacOS/zisla"),
            31: process(31, 1, "/tmp/zisla.app/Contents/MacOS/zisla-other"),
        }
        self.assertEqual(set(monitor.select_processes(table, "all")), {10, 11, 12, 20})
        self.assertEqual(set(monitor.select_processes(table, "debug")), {10, 11, 12})
        self.assertEqual(set(monitor.select_processes(table, "release")), {20})
        selected = monitor.select_processes(table, "all", 11)
        self.assertEqual(set(selected), {11, 12})
        self.assertEqual(selected[12]["root_pid"], 11)
        self.assertEqual(monitor.select_processes({}, "all"), {})

    def test_process_table_preserves_spaces_without_arguments(self):
        output = " 10 1 /tmp/a b/zisla-debug.app/Contents/MacOS/zisla\n 11 10 /usr/bin/perl\n"
        with patch.object(monitor.subprocess, "run", return_value=subprocess.CompletedProcess([], 0, output)) as run:
            table = monitor.process_table()
        self.assertIn("a b/", table[10]["executable"])
        self.assertEqual(run.call_args.args[0], ["/bin/ps", "-axo", "pid=,ppid=,comm="])
        self.assertEqual(table[11]["ppid"], 10)

    def test_network_discards_initial_lifetime_counts_and_uses_named_columns(self):
        output = ",bytes_out,bytes_in,\nzisla.10,9000,8000,\n,bytes_out,bytes_in,\nzisla.10,20,40,\nhelper.with.dots.11,0,3,\n"
        self.assertEqual(monitor.parse_network(output), {
            10: {"network_in_bytes_delta": 40, "network_out_bytes_delta": 20},
            11: {"network_in_bytes_delta": 3, "network_out_bytes_delta": 0},
        })
        self.assertEqual(monitor.parse_network(",bytes_in,bytes_out,\n,bytes_in,bytes_out,\n"), {})

    def test_network_failures_are_explicit(self):
        failures = [OSError("denied"), subprocess.TimeoutExpired("nettop", 6),
                    subprocess.CalledProcessError(1, "nettop")]
        for failure in failures:
            with self.subTest(failure=failure), patch.object(monitor.subprocess, "run", side_effect=failure):
                values, error = monitor.network_sample({10}, 1)
                self.assertEqual(values, {})
                self.assertIn("nettop:", error)
        with patch.object(monitor.subprocess, "run", return_value=subprocess.CompletedProcess([], 0, "broken")):
            self.assertIn("two samples", monitor.network_sample({10}, 1)[1])

    def test_network_command_filters_all_pids_and_has_a_timeout(self):
        with patch.object(monitor.subprocess, "run", return_value=subprocess.CompletedProcess(
                [], 0, ",bytes_in,bytes_out,\n,bytes_in,bytes_out,\n")) as run:
            monitor.network_sample({20, 10}, 2)
        command = run.call_args.args[0]
        self.assertEqual(command[-4:], ["-p", "10", "-p", "20"])
        self.assertIn("-d", command)
        self.assertEqual(run.call_args.kwargs["timeout"], 7)

    def test_bounded_malformed_network_inputs(self):
        generator = random.Random(6423)
        for _ in range(80):
            payload = ",bytes_in,bytes_out,\n,bytes_in,bytes_out,\n" + "".join(
                generator.choice("abc.,-123\n\"") for _ in range(generator.randrange(1, 90)))
            with patch.object(monitor.subprocess, "run", return_value=subprocess.CompletedProcess([], 0, payload)):
                values, error = monitor.network_sample({10}, 1)
                self.assertTrue(error or isinstance(values, dict))

    def test_interval_rates_cpi_and_multicore_cpu(self):
        before = metrics(instructions=100, cycles=200)
        after = metrics(sampled_at=3.0, cpu_user_seconds=3, cpu_system_seconds=1,
                        disk_read_bytes=200, disk_write_bytes=60, instructions=120, cycles=230)
        sample = monitor.process_sample(process(10, 1, "zisla"), before, after,
                                        {"network_in_bytes_delta": 400, "network_out_bytes_delta": 20}, 2)
        self.assertEqual(sample["cpu_percent"], 200)
        self.assertEqual(sample["disk_read_bytes_per_second"], 100)
        self.assertEqual(sample["disk_write_bytes_per_second"], 30)
        self.assertEqual(sample["network_in_bytes_per_second"], 200)
        self.assertEqual(sample["cpi"], 1.5)
        self.assertNotIn("sampled_at", sample)

    def test_pid_reuse_missing_counters_and_decreasing_counters(self):
        before = metrics(instructions=100, cycles=200, disk_read_bytes=80)
        for after in (metrics(start=101, sampled_at=2), metrics(start=None, sampled_at=2),
                      metrics(sampled_at=1), metrics(sampled_at=2, cpu_user_seconds=None,
                              instructions=None, cycles=None, disk_read_bytes=20)):
            with self.subTest(after=after):
                sample = monitor.process_sample(process(10, 1, "zisla"), before, after, {}, 1)
                self.assertIsNone(sample["cpu_percent"])
                self.assertIsNone(sample["cpi"])
                self.assertIsNone(sample["disk_read_bytes_per_second"])
                self.assertIsNone(sample["network_in_bytes_per_second"])
                self.assertTrue(sample["errors"])

    def test_initial_read_failure_remains_visible_after_recovery(self):
        before = metrics(start=None, errors=["proc_pid_rusage: denied"])
        after = metrics(sampled_at=2, resident_bytes=9000, threads=8)
        sample = monitor.process_sample(process(10, 1, "zisla"), before, after, {}, 1)
        self.assertIn("proc_pid_rusage: denied", sample["errors"])
        self.assertIsNone(sample["cpu_percent"])
        self.assertIsNone(sample["resident_bytes"])
        self.assertIsNone(sample["threads"])

    def test_replacement_process_metrics_do_not_leak_into_sample_or_totals(self):
        target = process(10, 1, "zisla")
        before = metrics(resident_bytes=3000, threads=2)
        after = metrics(start=200, sampled_at=2, resident_bytes=9000, threads=8, disk_read_bytes=500)
        sample = monitor.process_sample(target, before, after, {"network_in_bytes_delta": 400}, 1)
        for field in ("resident_bytes", "threads", "disk_read_bytes", "network_in_bytes_delta"):
            self.assertIsNone(sample[field], field)
        self.assertIsNone(monitor.totals([sample])["threads"])
        after["start_abstime"] = before["start_abstime"]
        self.assertEqual(monitor.process_sample(target, before, after, {}, 1)["threads"], 8)

    def test_totals_do_not_hide_partial_data_and_weight_cpi(self):
        first = dict.fromkeys(monitor.TOTAL_FIELDS, 1)
        second = dict.fromkeys(monitor.TOTAL_FIELDS, 2)
        first.update(cycles_delta=20, instructions_delta=10)
        second.update(cycles_delta=80, instructions_delta=40)
        result = monitor.totals([first, second])
        self.assertEqual(result["cpi"], 2)
        self.assertEqual(result["threads"], 3)
        second["threads"] = None
        self.assertIsNone(monitor.totals([first, second])["threads"])
        self.assertTrue(all(value is None for value in monitor.totals([]).values()))

    def test_native_mach_ticks_and_permission_failure(self):
        native = monitor.NativeMetrics.__new__(monitor.NativeMetrics)
        native.tick_seconds = 125 / 3 / 1e9

        class Library:
            def proc_pid_rusage(self, pid, flavor, pointer):
                usage = pointer._obj
                usage.user_time = 24_000_000
                usage.system_time = 48_000_000
                usage.phys_footprint = 1000
                usage.logical_writes = 3
                return 0

            def proc_pidinfo(self, pid, flavor, argument, pointer, size):
                pointer._obj.threadnum = 7
                return size

        native.lib = Library()
        result = native.read(10)
        self.assertAlmostEqual(result["cpu_user_seconds"], 1)
        self.assertAlmostEqual(result["cpu_system_seconds"], 2)
        self.assertEqual(result["footprint_bytes"], 1000)
        self.assertEqual(result["logical_writes"], 3)
        self.assertEqual(result["threads"], 7)
        self.assertIsNone(result["instructions"])
        with patch.object(native.lib, "proc_pid_rusage", return_value=-1), patch.object(native.lib, "proc_pidinfo", return_value=0):
            ctypes.set_errno(errno.EPERM)
            result = native.read(10)
        self.assertIsNone(result["footprint_bytes"])
        self.assertIsNone(result["threads"])
        self.assertEqual(len(result["errors"]), 2)

    def test_native_initialization_converts_intel_and_apple_silicon_ticks(self):
        for numerator, denominator in ((1, 1), (125, 3)):
            library = unittest.mock.Mock()
            system = unittest.mock.Mock()

            def timebase(pointer):
                pointer._obj.numer = numerator
                pointer._obj.denom = denominator
                return 0

            system.mach_timebase_info.side_effect = timebase
            with self.subTest(numerator=numerator, denominator=denominator), \
                 patch.object(monitor.ctypes, "CDLL", side_effect=[library, system]):
                native = monitor.NativeMetrics()
            self.assertEqual(native.tick_seconds, numerator / denominator / 1e9)

    def test_invalid_timebase_stops_before_output_creation(self):
        for status, denominator in ((1, 3), (0, 0)):
            library = unittest.mock.Mock()
            system = unittest.mock.Mock()

            def timebase(pointer):
                pointer._obj.numer = 125
                pointer._obj.denom = denominator
                return status

            system.mach_timebase_info.side_effect = timebase
            with self.subTest(status=status, denominator=denominator), \
                 patch.object(monitor.ctypes, "CDLL", side_effect=[library, system]), \
                 self.assertRaisesRegex(RuntimeError, "mach_timebase_info failed"):
                monitor.NativeMetrics()

    def test_wait_launch_exit_and_restart_are_rediscovered(self):
        options = argparse.Namespace(samples=4, interval=1, variant="all", pid=None)
        app = process(10, 1, "/Applications/zisla.app/Contents/MacOS/zisla")
        restarted = process(20, 1, app["executable"])
        native = unittest.mock.Mock()
        native.read.side_effect = [metrics(), metrics(sampled_at=2), metrics(start=200), metrics(start=200, sampled_at=2)]
        output = io.StringIO()
        with patch.object(monitor, "process_table", side_effect=[{}, {10: app}, {}, {20: restarted}]), \
             patch.object(monitor, "network_sample", return_value=({}, "nettop: denied")), \
             patch.object(monitor.time, "sleep"):
            monitor.monitor(options, output, native)
        rows = [json.loads(line) for line in output.getvalue().splitlines()]
        self.assertEqual(set(rows[0]["total_fields"]), set(rows[-1]["totals"]))
        self.assertEqual([row["state"] for row in rows[1:]], ["waiting", "running", "waiting", "running"])
        self.assertEqual(rows[-1]["processes"][0]["pid"], 20)
        self.assertEqual(rows[-1]["errors"], ["nettop: denied"])

    def test_pid_metadata_does_not_claim_automatic_variant_discovery(self):
        options = argparse.Namespace(samples=0, interval=1, variant="all", pid=42)
        output = io.StringIO()
        monitor.monitor(options, output, unittest.mock.Mock())
        metadata = json.loads(output.getvalue())
        self.assertEqual(metadata["variant"], "pid")
        self.assertEqual(metadata["pid"], 42)

    def test_pid_recording_stops_on_exit_or_reuse_between_windows(self):
        options = argparse.Namespace(samples=2, interval=1, variant="all", pid=42)
        original = {42: process(42, 1, "/tmp/target")}
        replacement = {42: process(42, 1, "/tmp/replacement"), 43: process(43, 42, "/tmp/helper")}
        for next_table in ({}, replacement):
            native = unittest.mock.Mock()
            native.read.side_effect = [
                metrics(), metrics(sampled_at=2), metrics(start=200), metrics(start=201),
                metrics(start=200, sampled_at=2), metrics(start=201, sampled_at=2),
            ]
            output = io.StringIO()
            with self.subTest(next_table=next_table), \
                 patch.object(monitor, "process_table", side_effect=[original, next_table]), \
                 patch.object(monitor, "network_sample", return_value=({}, None)), \
                 patch.object(monitor.time, "sleep"), patch("sys.stderr", io.StringIO()) as error:
                monitor.monitor(options, output, native)
                rows = [json.loads(line) for line in output.getvalue().splitlines()]
                self.assertEqual(len(rows), 2)
                self.assertEqual(rows[1]["processes"][0]["executable"], "/tmp/target")
                self.assertNotIn(unittest.mock.call(43), native.read.call_args_list)
                self.assertIn("PID 42", error.getvalue())

    def test_pid_recording_rejects_missing_or_unreadable_initial_identity(self):
        options = argparse.Namespace(samples=1, interval=1, variant="all", pid=42)
        native = unittest.mock.Mock()
        native.read.return_value = metrics(start=None, errors=["permission denied"])
        for table in ({}, {42: process(42, 1, "/tmp/target")}):
            with self.subTest(table=table), patch.object(monitor, "process_table", return_value=table), \
                 patch.object(monitor, "network_sample", return_value=({}, None)), \
                 patch.object(monitor.time, "sleep"), self.assertRaisesRegex(RuntimeError, "PID 42"):
                monitor.monitor(options, io.StringIO(), native)

    def test_cli_rejects_invalid_numbers_and_conflicting_selection(self):
        for arguments in (["--interval", "0"], ["--samples", "-1"], ["--interval", "nan"],
                          ["--pid", "0"], ["--variant", "debug", "--pid", "1"]):
            with self.subTest(arguments=arguments), self.assertRaises(SystemExit), patch("sys.stderr", io.StringIO()):
                monitor.main(["--output", "/unused", *arguments])

    def test_cli_defaults_and_platform_requirement(self):
        with tempfile.TemporaryDirectory() as temporary:
            target = Path(temporary) / "performance.jsonl"
            with patch.object(monitor.sys, "platform", "darwin"), patch.object(monitor, "NativeMetrics"), \
                 patch.object(monitor, "monitor") as record, patch("sys.stderr", io.StringIO()):
                self.assertEqual(monitor.main(["--output", str(target)]), 0)
            options = record.call_args.args[0]
            self.assertEqual(options.interval, 1)
            self.assertEqual(options.variant, "all")
            self.assertIsNone(options.samples)
            self.assertIsNone(options.pid)
            target.unlink()
            with patch.object(monitor.sys, "platform", "linux"), patch("sys.stderr", io.StringIO()), self.assertRaises(SystemExit):
                monitor.main(["--output", str(target)])
            self.assertFalse(target.exists())

    def test_output_is_private_exclusive_and_creates_parents(self):
        with tempfile.TemporaryDirectory() as temporary:
            target = Path(temporary) / "folder with spaces/performance.jsonl"
            with patch.object(monitor.sys, "platform", "darwin"), patch.object(monitor, "NativeMetrics"), \
                 patch.object(monitor, "monitor", side_effect=lambda options, output, native: output.write("saved\n")), \
                 patch("sys.stderr", io.StringIO()):
                self.assertEqual(monitor.main(["--output", str(target)]), 0)
                self.assertEqual(target.stat().st_mode & 0o777, 0o600)
                self.assertEqual(monitor.main(["--output", str(target)]), 1)
                self.assertEqual(target.read_text(), "saved\n")
                link = Path(temporary) / "symlink.jsonl"
                link.symlink_to(target)
                self.assertEqual(monitor.main(["--output", str(link)]), 1)
                self.assertEqual(target.read_text(), "saved\n")

    def test_disk_full_is_reported_and_signal_handler_is_restored(self):
        with tempfile.TemporaryDirectory() as temporary:
            target = Path(temporary) / "performance.jsonl"
            previous = signal.getsignal(signal.SIGTERM)
            error = io.StringIO()
            with patch.object(monitor.sys, "platform", "darwin"), patch.object(monitor, "NativeMetrics"), \
                 patch.object(monitor, "monitor", side_effect=OSError(errno.ENOSPC, "injected disk full")), \
                 patch("sys.stderr", error):
                self.assertEqual(monitor.main(["--output", str(target)]), 1)
            self.assertIn("injected disk full", error.getvalue())
            self.assertEqual(signal.getsignal(signal.SIGTERM), previous)

    def test_unwritable_parent_and_process_query_failure_are_reported(self):
        with tempfile.TemporaryDirectory() as temporary:
            parent = Path(temporary) / "file"
            parent.write_text("preserve")
            with patch.object(monitor.sys, "platform", "darwin"), patch.object(monitor, "NativeMetrics"), \
                 patch("sys.stderr", io.StringIO()):
                self.assertEqual(monitor.main(["--output", str(parent / "performance.jsonl")]), 1)
                self.assertEqual(parent.read_text(), "preserve")
            target = Path(temporary) / "performance.jsonl"
            with patch.object(monitor.sys, "platform", "darwin"), patch.object(monitor, "NativeMetrics"), \
                 patch.object(monitor, "process_table", side_effect=subprocess.TimeoutExpired("ps", 5)), \
                 patch("sys.stderr", io.StringIO()):
                self.assertEqual(monitor.main(["--output", str(target)]), 1)
            self.assertEqual(json.loads(target.read_text())["type"], "metadata")

    def test_interrupt_closes_output_and_preserves_complete_rows(self):
        with tempfile.TemporaryDirectory() as temporary:
            target = Path(temporary) / "performance.jsonl"

            def interrupted(options, output, native):
                output.write('{"type":"sample"}\n')
                raise KeyboardInterrupt

            with patch.object(monitor.sys, "platform", "darwin"), patch.object(monitor, "NativeMetrics"), \
                 patch.object(monitor, "monitor", side_effect=interrupted), patch("sys.stderr", io.StringIO()):
                self.assertEqual(monitor.main(["--output", str(target)]), 0)
            self.assertEqual(json.loads(target.read_text()), {"type": "sample"})

    @unittest.skipUnless(sys.platform == "darwin", "macOS libproc integration")
    def test_live_pid_sampling_and_cancellation_clean_up_nettop(self):
        with tempfile.TemporaryDirectory() as temporary:
            target = Path(temporary) / "live.jsonl"
            command = [sys.executable, "-B", str(SCRIPT), "--pid", str(os.getpid()), "--output", str(target)]
            completed = subprocess.run([*command, "--samples", "1"], capture_output=True, text=True, timeout=10)
            self.assertEqual(completed.returncode, 0, completed.stderr)
            rows = [json.loads(line) for line in target.read_text().splitlines()]
            self.assertEqual(len(rows), 2)
            sample = next(item for item in rows[1]["processes"] if item["pid"] == os.getpid())
            self.assertGreater(sample["resident_bytes"], 0)
            self.assertGreater(sample["footprint_bytes"], 0)
            self.assertGreater(sample["threads"], 0)
            self.assertIsNotNone(sample["cpu_percent"])

            cancelled = Path(temporary) / "cancelled.jsonl"
            with subprocess.Popen([sys.executable, "-B", str(SCRIPT), "--pid", str(os.getpid()),
                                   "--interval", "30", "--output", str(cancelled)],
                                  stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True) as recording:
                try:
                    self.assertIn("Recording to", recording.stderr.readline())
                    deadline = time.monotonic() + 5
                    while time.monotonic() < deadline:
                        children = [item for item in monitor.process_table().values()
                                    if item["ppid"] == recording.pid and item["executable"] == "/usr/bin/nettop"]
                        if children:
                            break
                        time.sleep(0.01)
                    self.assertTrue(children, "recording did not start nettop")
                    recording.send_signal(signal.SIGTERM)
                    _, errors = recording.communicate(timeout=5)
                    self.assertEqual(recording.returncode, 0, errors)
                    self.assertEqual(json.loads(cancelled.read_text())["type"], "metadata")
                finally:
                    if recording.poll() is None:
                        recording.kill()
                        recording.wait()
            table = monitor.process_table()
            self.assertFalse(any(item["ppid"] == recording.pid for item in table.values()))


if __name__ == "__main__":
    unittest.main(verbosity=2)
