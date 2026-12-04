"""Real-package checks for Blocky Dungeons (g2021)."""

from __future__ import annotations

import os
import shutil
import subprocess
import tempfile
import unittest
import zipfile
from pathlib import Path

from bglx.pack import inject, list_info, verify

REPO = Path(__file__).resolve().parents[1]
DEFAULT_G2021 = (
    REPO.parent
    / "engine2-packs-work"
    / "zips"
    / "g2021"
    / "g2021.1666872372785.zip"
)
G2021 = Path(os.environ.get("BGLX_G2021", DEFAULT_G2021))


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


@unittest.skipUnless(G2021.exists(), f"g2021 package not found: {G2021}")
class G2021PackageTests(unittest.TestCase):
    def test_plugin_inject_and_surface_boot(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            tmp_path = Path(tmp)
            source = tmp_path / "g2021.zip"
            shutil.copy2(G2021, source)
            out = tmp_path / "g2021-bglx.zip"
            result = inject(source, out, scripts=[REPO / "premade" / "g2021"])
            self.assertEqual(result.game_id, "g2021")
            self.assertEqual(result.mode, "plugin")
            errors, warnings = verify(out)
            self.assertEqual(errors, [], warnings)
            info = list_info(out)
            self.assertEqual(info["game"], "g2021")
            self.assertEqual(info["scripts"], ["init", "panel"])

            lua = find_lua()
            if not lua:
                self.skipTest("no Lua 5.3 binary available (set BGLX_LUA)")
            extract = tmp_path / "extract"
            with zipfile.ZipFile(out) as zf:
                for name in zf.namelist():
                    if name.startswith("plugin/bglx/"):
                        zf.extract(name, extract)
            proc = subprocess.run(
                [
                    lua,
                    str(REPO / "tests" / "test_g2021_surface.lua"),
                    str(REPO),
                ],
                capture_output=True,
                text=True,
            )
            self.assertEqual(proc.returncode, 0, proc.stdout + proc.stderr)
            self.assertIn("0 failed", proc.stdout)


if __name__ == "__main__":
    unittest.main()
