#!/bin/zsh
set -euo pipefail

python3 - "${0:A:h:h:h}/Sources/ZislaKit/LidClosedDisplaySession.swift" <<'PYTHON'
import pathlib
import os
import select
import shlex
import socket
import subprocess
import sys
import tempfile
import textwrap
import unittest

source = pathlib.Path(sys.argv[1]).read_text()
manual_script = textwrap.dedent(source.split('static let manualScript = #"""\n', 1)[1].split('"""#', 1)[0])
script = textwrap.dedent(source.split('static let script = #"""\n', 1)[1].split('"""#', 1)[0])


class SessionTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory(prefix="zisla-lid-session-test-")
        self.root = pathlib.Path(self.temp.name)
        self.state = self.root / "state"
        self.state.write_text("0")
        self.process = None
        fake = self.root / "fake-pmset"
        fake.write_text(textwrap.dedent('''\
            #!/bin/sh
            root=$(/usr/bin/dirname "$0")
            if [ "$*" = '-g' ]; then
                [ ! -f "$root/read-fail" ] || exit 1
                if [ -f "$root/output" ]; then /bin/cat "$root/output"; exit; fi
                printf 'System-wide power settings:\n'
                value=$(/bin/cat "$root/state")
                if [ "$value" != missing ]; then printf ' SleepDisabled    %s\n' "$value"; fi
                printf 'Currently in use:\n sleep 1\n displaysleep 10\n'
                [ ! -f "$root/read-output-fail" ] || exit 1
                exit 0
            fi
            [ "$1 $2" = '-a disablesleep' ] || exit 2
            printf '%s\n' "$*" >> "$root/writes"
            if [ -f "$root/chatter" ]; then printf 'pmset notice\n'; fi
            if [ "$3" = 1 ]; then
                [ ! -f "$root/enable-fail" ] || exit 1
                [ ! -f "$root/enable-noop" ] || exit 0
                printf 1 > "$root/state"
                if [ -p "$root/enable-gate" ]; then
                    printf 'changed\n' >&2
                    IFS= read -r ready < "$root/enable-gate"
                fi
                [ ! -f "$root/enable-partial-fail" ] || exit 1
            else
                if [ -f "$root/restore-fail-once" ]; then
                    /bin/rm "$root/restore-fail-once"
                    exit 1
                fi
                [ ! -f "$root/restore-fail" ] || exit 1
                [ ! -f "$root/restore-noop" ] || exit 0
                printf '%s' "$3" > "$root/state"
            fi
            '''))
        fake.chmod(0o700)
        sudo = self.root / "fake-sudo"
        sudo.write_text(textwrap.dedent('''\
            #!/bin/sh
            root=$(/usr/bin/dirname "$0")
            [ "$1" = -n ] && [ "$2" = -- ] || exit 1
            shift 2
            [ "$1" = "$root/fake-pmset" ] || exit 1
            shift
            case "$*" in '-a disablesleep 0'|'-a disablesleep 1') ;; *) exit 1 ;; esac
            printf '%s\n' "$*" >> "$root/sudo-calls"
            [ ! -f "$root/sudo-denied" ] || exit 1
            exec "$root/fake-pmset" "$@"
            '''))
        sudo.chmod(0o700)
        self.script = (script.replace("/usr/bin/pmset", shlex.quote(str(fake)))
                      .replace("/usr/bin/sudo", shlex.quote(str(sudo))))

    def tearDown(self):
        if self.process:
            if not self.process.stdin.closed:
                self.process.stdin.close()
            try:
                self.process.wait(timeout=5)
            except subprocess.TimeoutExpired:
                self.process.kill()
                self.process.wait(timeout=5)
            self.process.stdout.close()
            self.process.stderr.close()
        self.temp.cleanup()

    def start(self, mode="manual"):
        self.process = subprocess.Popen(
            ["/bin/bash", "-p", "-c", self.script, "zisla-keep-awake", mode],
            stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.PIPE,
            text=True,
        )

    def line(self):
        self.assertTrue(select.select([self.process.stdout], [], [], 5)[0], "helper response timed out")
        return self.process.stdout.readline().strip()

    def send(self, command):
        self.process.stdin.write(command)
        self.process.stdin.flush()

    def stop(self):
        self.send("s")
        return self.line()

    def assert_restored(self):
        self.assertEqual(self.process.wait(timeout=5), 0)
        self.assertEqual(self.state.read_text(), "0")

    def test_timed_connection_loss_restores_sleep(self):
        self.start("timed")
        self.assertEqual(self.line(), "ready")
        self.assertEqual(self.state.read_text(), "1")
        self.process.stdin.close()
        self.assert_restored()

    def test_timed_stop_retries_one_restore_failure(self):
        (self.root / "restore-fail-once").touch()
        self.start("timed")
        self.assertEqual(self.line(), "ready")
        self.assertEqual(self.stop(), "restored")
        self.assert_restored()
        self.assertEqual((self.root / "writes").read_text().splitlines(), ["-a disablesleep 1", "-a disablesleep 0", "-a disablesleep 0"])

    def test_timed_disconnect_retries_one_restore_failure(self):
        (self.root / "restore-fail-once").touch()
        self.start("timed")
        self.assertEqual(self.line(), "ready")
        self.process.stdin.close()
        self.assert_restored()
        self.assertEqual((self.root / "writes").read_text().splitlines(), ["-a disablesleep 1", "-a disablesleep 0", "-a disablesleep 0"])

    def test_persistent_timed_restore_failure_stays_unresolved_and_retryable(self):
        failure = self.root / "restore-fail"
        failure.touch()
        self.start("timed")
        self.assertEqual(self.line(), "ready")
        self.assertEqual(self.stop(), "failed")
        self.assertEqual(self.state.read_text(), "1")
        self.assertEqual((self.root / "writes").read_text().splitlines(), ["-a disablesleep 1", "-a disablesleep 0", "-a disablesleep 0"])
        failure.unlink()
        self.assertEqual(self.stop(), "restored")
        self.assert_restored()

    def test_persistent_disconnect_failure_reports_an_unsuccessful_exit(self):
        (self.root / "restore-fail").touch()
        self.start("timed")
        self.assertEqual(self.line(), "ready")
        self.process.stdin.close()
        self.assertNotEqual(self.process.wait(timeout=5), 0)
        self.assertEqual(self.state.read_text(), "1")
        self.assertEqual((self.root / "writes").read_text().splitlines(), ["-a disablesleep 1", "-a disablesleep 0", "-a disablesleep 0"])

    def test_timed_stop_preserves_the_existing_sleep_override(self):
        self.state.write_text("1")
        self.start("timed")
        self.assertEqual(self.line(), "ready")
        self.assertEqual(self.stop(), "restored")
        self.assertEqual(self.process.wait(timeout=5), 0)
        self.assertEqual(self.state.read_text(), "1")
        self.assertFalse((self.root / "writes").exists())

    def test_manual_enable_during_a_timer_persists_on_exit(self):
        self.start("timed")
        self.assertEqual(self.line(), "ready")
        self.send("m")
        self.process.stdin.close()
        self.assertEqual(self.process.wait(timeout=5), 0)
        self.assertEqual(self.state.read_text(), "1")

    def test_manual_disable_during_a_timer_restores_only_when_the_timer_ends(self):
        self.state.write_text("1")
        self.start()
        self.assertEqual(self.line(), "ready")
        self.send("t")
        self.assertEqual(self.state.read_text(), "1")
        self.process.stdin.close()
        self.assert_restored()

    def test_mode_changes_are_ordered_and_only_stop_replies(self):
        self.state.write_text("1")
        self.start("timed")
        self.assertEqual(self.line(), "ready")
        self.send("mt")
        self.assertEqual(self.state.read_text(), "1")
        self.assertEqual(self.stop(), "restored")
        self.assert_restored()

    def test_each_toggle_executes_its_requested_command(self):
        self.start()
        self.assertEqual(self.line(), "ready")
        self.assertEqual(self.state.read_text(), "1")
        self.assertEqual(self.stop(), "restored")
        self.assert_restored()
        self.assertEqual((self.root / "writes").read_text().splitlines(), ["-a disablesleep 1", "-a disablesleep 0"])
        self.assertEqual((self.root / "sudo-calls").read_text().splitlines(), ["-a disablesleep 1", "-a disablesleep 0"])

    def test_revoked_permission_fails_without_prompting_or_changing_power_settings(self):
        (self.root / "sudo-denied").touch()
        self.start()
        self.assertEqual(self.line(), "")
        self.assertNotEqual(self.process.wait(timeout=5), 0)
        self.assertEqual(self.state.read_text(), "0")
        self.assertFalse((self.root / "writes").exists())

    def test_disconnect_preserves_sleep_until_manual_disable_after_restart(self):
        self.start()
        with self.process as first_session:
            self.assertEqual(self.line(), "ready")
            first_session.stdin.close()
            self.assertEqual(first_session.wait(timeout=5), 0)
        self.assertEqual(self.state.read_text(), "1")

        self.start()
        self.assertEqual(self.line(), "ready")
        self.assertEqual(self.stop(), "restored")
        self.assert_restored()
        commands = ["-a disablesleep 1", "-a disablesleep 1", "-a disablesleep 0"]
        self.assertEqual((self.root / "writes").read_text().splitlines(), commands)
        self.assertEqual((self.root / "sudo-calls").read_text().splitlines(), commands)

    def test_disable_writes_normal_sleep_even_if_the_system_state_already_changed(self):
        self.start()
        self.assertEqual(self.line(), "ready")
        self.state.write_text("0")

        self.assertEqual(self.stop(), "restored")

        self.assert_restored()
        self.assertEqual((self.root / "writes").read_text().splitlines(), ["-a disablesleep 1", "-a disablesleep 0"])

    def test_failed_disable_command_cannot_report_success_from_an_existing_normal_state(self):
        self.start()
        self.assertEqual(self.line(), "ready")
        self.state.write_text("0")
        (self.root / "restore-fail").touch()

        self.assertEqual(self.stop(), "failed")
        self.assertIsNone(self.process.poll())
        (self.root / "restore-fail").unlink()
        self.assertEqual(self.stop(), "restored")
        self.assert_restored()

    def test_unset_setting_means_normal_sleep(self):
        self.state.write_text("missing")
        self.start()
        self.assertEqual(self.line(), "ready")
        self.assertEqual(self.stop(), "restored")
        self.assert_restored()

    def test_command_output_cannot_be_mistaken_for_a_session_response(self):
        (self.root / "chatter").touch()
        self.start()
        self.assertEqual(self.line(), "ready")
        self.assertEqual(self.stop(), "restored")
        self.assert_restored()

    def test_helper_termination_preserves_sleep_disabled(self):
        self.start()
        self.assertEqual(self.line(), "ready")
        self.process.terminate()
        self.process.wait(timeout=5)
        self.assertEqual(self.state.read_text(), "1")
        self.assertEqual((self.root / "writes").read_text().splitlines(), ["-a disablesleep 1"])

    def test_app_crash_before_ready_still_restores_sleep(self):
        gate = self.root / "enable-gate"
        os.mkfifo(gate)
        parent, child = socket.socketpair()
        process = subprocess.Popen(
            ["/bin/bash", "-p", "-c", self.script, "zisla-keep-awake", "manual"],
            stdin=child, stdout=child, stderr=subprocess.PIPE, text=True,
        )
        child.close()
        try:
            self.assertTrue(select.select([process.stderr], [], [], 5)[0])
            self.assertEqual(process.stderr.readline().strip(), "changed")
            parent.close()
            with gate.open("w") as stream:
                stream.write("continue\n")
            self.assertNotEqual(process.wait(timeout=5), 0)
            self.assertEqual(self.state.read_text(), "0", f"exit={process.returncode}: {process.stderr.read()}")
        finally:
            parent.close()
            if process.poll() is None:
                process.kill()
                process.wait(timeout=5)
            process.stderr.close()

    def test_invalid_command_cannot_be_executed_or_restore_sleep(self):
        self.start()
        self.assertEqual(self.line(), "ready")
        self.process.stdin.write("?touch " + str(self.root / "injected") + "\n")
        self.process.stdin.flush()
        self.assertNotEqual(self.process.wait(timeout=5), 0)
        self.assertFalse((self.root / "injected").exists())
        self.assertEqual(self.state.read_text(), "1")
        self.assertEqual((self.root / "writes").read_text().splitlines(), ["-a disablesleep 1"])

    def test_failed_read_never_changes_power_settings(self):
        for failure in ["read-fail", "read-output-fail"]:
            with self.subTest(failure=failure):
                flag = self.root / failure
                flag.touch()
                self.start()
                self.assertEqual(self.line(), "")
                self.assertNotEqual(self.process.wait(timeout=5), 0)
                self.assertFalse((self.root / "writes").exists())
                flag.unlink()
                for stream in [self.process.stdin, self.process.stdout, self.process.stderr]:
                    stream.close()

    def test_malformed_settings_cannot_become_shell_arguments(self):
        for value in ["2", "-1", "01", "1 extra", "$(touch injected)", "0\n SleepDisabled 1"]:
            with self.subTest(value=value):
                self.state.write_text(value)
                self.start()
                self.assertEqual(self.line(), "")
                self.assertNotEqual(self.process.wait(timeout=5), 0)
                self.assertFalse((self.root / "writes").exists())
                for stream in [self.process.stdin, self.process.stdout, self.process.stderr]:
                    stream.close()

    def test_missing_system_header_is_not_assumed_to_mean_normal_sleep(self):
        (self.root / "output").write_text("Currently in use:\n sleep 0\n")
        self.start()
        self.assertEqual(self.line(), "")
        self.assertNotEqual(self.process.wait(timeout=5), 0)
        self.assertFalse((self.root / "writes").exists())

    def test_failed_enable_including_a_partial_write_is_rolled_back(self):
        for failure in ["enable-fail", "enable-partial-fail", "enable-noop"]:
            with self.subTest(failure=failure):
                flag = self.root / failure
                flag.touch()
                self.start()
                self.assertEqual(self.line(), "")
                self.assertNotEqual(self.process.wait(timeout=5), 0)
                self.assertEqual(self.state.read_text(), "0")
                flag.unlink()
                for stream in [self.process.stdin, self.process.stdout, self.process.stderr]:
                    stream.close()

    def test_failed_enable_preserves_sleep_disabled_before_this_app_started(self):
        self.state.write_text("1")
        (self.root / "enable-partial-fail").touch()
        self.start()
        self.assertEqual(self.line(), "")
        self.assertNotEqual(self.process.wait(timeout=5), 0)
        self.assertEqual(self.state.read_text(), "1")
        self.assertEqual((self.root / "writes").read_text().splitlines(), ["-a disablesleep 1"])

    def test_restore_failure_keeps_the_session_available_for_retry(self):
        self.start()
        self.assertEqual(self.line(), "ready")
        for failure in ["restore-fail", "restore-noop"]:
            flag = self.root / failure
            flag.touch()
            self.assertEqual(self.stop(), "failed")
            self.assertIsNone(self.process.poll())
            self.assertEqual(self.state.read_text(), "1")
            flag.unlink()
        self.assertEqual(self.stop(), "restored")
        self.assert_restored()


class ManualCommandTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory(prefix="zisla-manual-sleep-test-")
        self.root = pathlib.Path(self.temp.name)
        self.state = self.root / "state"
        self.state.write_text("0")
        fake = self.root / "fake-pmset"
        fake.write_text(textwrap.dedent('''\
            #!/bin/sh
            root=$(/usr/bin/dirname "$0")
            if [ "$*" = '-g' ]; then
                [ ! -f "$root/read-fail" ] || exit 1
                if [ -f "$root/output" ]; then /bin/cat "$root/output"; exit; fi
                printf 'System-wide power settings:\n'
                value=$(/bin/cat "$root/state")
                if [ "$value" != missing ]; then printf ' SleepDisabled    %s\n' "$value"; fi
                printf 'Currently in use:\n sleep 1\n displaysleep 10\n'
                exit 0
            fi
            [ "$1 $2" = '-a disablesleep' ] || exit 2
            printf '%s\n' "$*" >> "$root/writes"
            if [ "$3" = 1 ]; then
                [ ! -f "$root/enable-fail" ] || exit 1
                [ ! -f "$root/enable-noop" ] || exit 0
                printf 1 > "$root/state"
                [ ! -f "$root/enable-partial-fail" ] || exit 1
            else
                [ ! -f "$root/restore-fail" ] || exit 1
                [ ! -f "$root/restore-noop" ] || exit 0
                printf '%s' "$3" > "$root/state"
            fi
            '''))
        fake.chmod(0o700)
        sudo = self.root / "fake-sudo"
        sudo.write_text(textwrap.dedent('''\
            #!/bin/sh
            root=$(/usr/bin/dirname "$0")
            [ "$1" = -n ] && [ "$2" = -- ] || exit 1
            shift 2
            [ "$1" = "$root/fake-pmset" ] || exit 1
            shift
            case "$*" in '-a disablesleep 0'|'-a disablesleep 1') ;; *) exit 1 ;; esac
            printf '%s\n' "$*" >> "$root/sudo-calls"
            [ ! -f "$root/sudo-denied" ] || exit 1
            exec "$root/fake-pmset" "$@"
            '''))
        sudo.chmod(0o700)
        self.script = (manual_script.replace("/usr/bin/pmset", shlex.quote(str(fake)))
                       .replace("/usr/bin/sudo", shlex.quote(str(sudo))))

    def tearDown(self):
        self.temp.cleanup()

    def run_manual(self, arg):
        return subprocess.run(
            ["/bin/bash", "-p", "-c", self.script, "zisla-keep-awake-manual", arg],
            stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.PIPE,
            text=True, timeout=5,
        )

    def test_enable_and_disable_run_only_the_two_commands(self):
        self.assertEqual(self.run_manual("1").returncode, 0)
        self.assertEqual(self.state.read_text(), "1")
        self.assertEqual(self.run_manual("0").returncode, 0)
        self.assertEqual(self.state.read_text(), "0")
        self.assertEqual((self.root / "writes").read_text().splitlines(), ["-a disablesleep 1", "-a disablesleep 0"])
        self.assertEqual((self.root / "sudo-calls").read_text().splitlines(), ["-a disablesleep 1", "-a disablesleep 0"])

    def test_direct_disable_from_enabled_state_writes_once(self):
        self.state.write_text("1")
        self.assertEqual(self.run_manual("0").returncode, 0)
        self.assertEqual(self.state.read_text(), "0")
        self.assertEqual((self.root / "writes").read_text().splitlines(), ["-a disablesleep 0"])

    def test_failed_enable_rolls_back_only_when_initially_enabled_sleep(self):
        for failure in ["enable-fail", "enable-partial-fail", "enable-noop"]:
            with self.subTest(failure=failure):
                self.state.write_text("0")
                flag = self.root / failure
                flag.touch()
                self.assertNotEqual(self.run_manual("1").returncode, 0)
                self.assertEqual(self.state.read_text(), "0")
                flag.unlink()

    def test_partial_enable_failure_preserves_existing_sleep_disabled(self):
        self.state.write_text("1")
        (self.root / "enable-partial-fail").touch()
        self.assertNotEqual(self.run_manual("1").returncode, 0)
        self.assertEqual(self.state.read_text(), "1")
        self.assertEqual((self.root / "writes").read_text().splitlines(), ["-a disablesleep 1"])

    def test_failed_noop_or_denied_disable_exits_nonzero(self):
        for failure in ["restore-fail", "restore-noop", "sudo-denied"]:
            with self.subTest(failure=failure):
                self.state.write_text("1")
                flag = self.root / failure
                flag.touch()
                self.assertNotEqual(self.run_manual("0").returncode, 0)
                self.assertEqual(self.state.read_text(), "1")
                flag.unlink()

    def test_invalid_arguments_and_malformed_pmset_fail_without_writing(self):
        for bad_arg in ["", "2", "1; touch " + str(self.root / "injected")]:
            with self.subTest(arg=bad_arg):
                self.assertNotEqual(self.run_manual(bad_arg).returncode, 0)
                self.assertFalse((self.root / "injected").exists())
                self.assertFalse((self.root / "writes").exists())
        (self.root / "output").write_text("Currently in use:\n SleepDisabled 1\n")
        self.assertNotEqual(self.run_manual("1").returncode, 0)
        self.assertFalse((self.root / "writes").exists())


unittest.main(argv=[sys.argv[0]])
PYTHON
