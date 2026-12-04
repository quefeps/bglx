"""Second real-package check: Anime Fighting Simulator (g2033).

Uses the existing g2033 hack build as the fixture; it is a full engine2 package
with a bytecode lua/main.lua. Skips on a clean tree.
"""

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
DEFAULT_G2033 = (
    REPO.parent
    / "BlockmanGO-App-Vault"
    / "engine2-g2033-hack"
    / "g2033_hack.zip"
)
G2033 = Path(os.environ.get("BGLX_G2033", DEFAULT_G2033))
EXAMPLES = REPO / "examples"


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


@unittest.skipUnless(G2033.exists(), f"g2033 package not found: {G2033}")
class G2033PackageTests(unittest.TestCase):
    def test_plugin_mode_inject_and_boot(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            tmp_path = Path(tmp)
            source = tmp_path / "g2033.zip"
            shutil.copy2(G2033, source)

            with zipfile.ZipFile(source) as zf:
                main_before = zf.read("lua/main.lua")

            out = tmp_path / "g2033-bglx.zip"
            result = inject(
                source,
                out,
                scripts=[EXAMPLES / "hello.lua", EXAMPLES / "toggle.lua"],
            )
            self.assertEqual(result.game_id, "g2033")
            self.assertEqual(result.mode, "plugin")

            with zipfile.ZipFile(out) as zf:
                self.assertEqual(zf.read("lua/main.lua"), main_before)
                names = zf.namelist()
                self.assertIn("plugin/bglx/lua/main.lua", names)
                self.assertIn("plugin/bglx/lua/client/bglx/core.lua", names)

            errors, warnings = verify(out)
            self.assertEqual(errors, [], warnings)
            info = list_info(out)
            self.assertEqual(info["mode"], "plugin")
            self.assertEqual(info["game"], "g2033")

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
                    str(REPO / "tests" / "test_injected_g2041.lua"),
                    str(extract / "plugin" / "bglx" / "lua"),
                    str(REPO),
                    "plugin",
                    str(extract),
                    "g2033",
                ],
                capture_output=True,
                text=True,
            )
            self.assertEqual(proc.returncode, 0, proc.stdout + proc.stderr)
            self.assertIn("0 failed", proc.stdout)

    def test_premade_surface_boots(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            tmp_path = Path(tmp)
            source = tmp_path / "g2033.zip"
            shutil.copy2(G2033, source)
            out = tmp_path / "g2033-surface.zip"
            inject(
                source,
                out,
                scripts=[REPO / "premade" / "g2033"],
            )
            errors, warnings = verify(out)
            self.assertEqual(errors, [], warnings)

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
                    str(REPO / "tests" / "test_injected_g2033_surface.lua"),
                    str(extract / "plugin" / "bglx" / "lua"),
                    str(REPO),
                    str(extract),
                ],
                capture_output=True,
                text=True,
            )
            self.assertEqual(proc.returncode, 0, proc.stdout + proc.stderr)
            self.assertIn("0 failed", proc.stdout)


if __name__ == "__main__":
    unittest.main()
