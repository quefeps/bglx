from __future__ import annotations

import os
import shutil
import subprocess
import unittest
from pathlib import Path

REPO = Path(__file__).resolve().parents[1]


def find_lua() -> str | None:
    env = os.environ.get("BGLX_LUA")
    if env and Path(env).exists():
        return env
    for name in ("lua5.3", "lua53", "lua"):
        path = shutil.which(name)
        if path:
            return path
    local = REPO.parent / "bg-work" / "decompiler" / "lua53" / "lua53"
    return str(local) if local.exists() else None


class ExternalRunnerTests(unittest.TestCase):
    def test_external_script_runner(self) -> None:
        lua = find_lua()
        if not lua:
            self.skipTest("no Lua 5.3 binary available (set BGLX_LUA)")
        proc = subprocess.run(
            [lua, str(REPO / "tests" / "test_external.lua"), str(REPO)],
            capture_output=True,
            text=True,
        )
        self.assertEqual(proc.returncode, 0, proc.stdout + proc.stderr)
        self.assertIn("0 failed", proc.stdout)


if __name__ == "__main__":
    unittest.main()
