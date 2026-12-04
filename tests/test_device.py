from __future__ import annotations

import tempfile
import unittest
from pathlib import Path

from bglx.device import (
    PACKAGE_IDS,
    DeviceError,
    build_plan,
    build_push_scripts_plan,
    remote_scripts,
    remote_zip,
)


class DevicePlanTests(unittest.TestCase):
    def test_remote_path(self) -> None:
        path = remote_zip("g2033", PACKAGE_IDS[0])
        self.assertIn("/map_temp/g2033/g2033.zip", path)
        self.assertIn(PACKAGE_IDS[0], path)

    def test_plan_has_backup_and_push(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            local = Path(tmp) / "g2033-bglx.zip"
            local.write_bytes(b"zip")
            plan = build_plan(local, "g2033", PACKAGE_IDS[0], adb="adb", serial="127.0.0.1:5555")
            self.assertEqual(len(plan.commands), 3)
            self.assertIn("mkdir -p", plan.commands[0][-1])
            self.assertIn(".bglx-backup", plan.commands[1][-1])
            self.assertIn("push", plan.commands[2])
            self.assertEqual(plan.commands[2][-1], plan.remote_path)
            self.assertIn("g2033/g2033.zip", plan.remote_path)

    def test_plan_without_backup_or_serial(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            local = Path(tmp) / "out.zip"
            local.write_bytes(b"zip")
            plan = build_plan(local, "g2041", PACKAGE_IDS[1], backup=False, remote_path="/tmp/game.zip")
            self.assertEqual(len(plan.commands), 2)
            self.assertEqual(plan.commands[1][1], "push")
            self.assertNotIn("-s", plan.commands[0])

    def test_bad_package(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            local = Path(tmp) / "out.zip"
            local.write_bytes(b"zip")
            with self.assertRaises(DeviceError):
                build_plan(local, "g2041", "not.a.package")

    def test_missing_local(self) -> None:
        with self.assertRaises(DeviceError):
            build_plan(Path("/no/such/file.zip"), "g2041", PACKAGE_IDS[0])

    def test_push_scripts_plan(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            directory = Path(tmp)
            one = directory / "one.lua"
            two = directory / "two.lua"
            one.write_text("return 1")
            two.write_text("return 2")
            plan = build_push_scripts_plan([one, two], "g2033", PACKAGE_IDS[0], serial="abc")
            self.assertEqual(plan.remote_dir, remote_scripts("g2033", PACKAGE_IDS[0]))
            self.assertEqual(len(plan.commands), 3)
            self.assertEqual(plan.commands[0][1:3], ["-s", "abc"])
            self.assertIn("one.lua", plan.commands[1][-1])
            self.assertIn("bglx/scripts", plan.remote_dir)


if __name__ == "__main__":
    unittest.main()
