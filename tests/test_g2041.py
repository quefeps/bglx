"""End-to-end check against the real Anime All Star (g2041) package.

The zip lives in the sibling BlockmanGO-App-Vault workspace; the test is skipped
when that repo is not around (for example on a clean clone).
"""

from __future__ import annotations

import hashlib
import os
import shutil
import subprocess
import tempfile
import unittest
import zipfile
from pathlib import Path

from bglx.pack import inject, verify

REPO = Path(__file__).resolve().parents[1]
DEFAULT_G2041 = (
    REPO.parent
    / "BlockmanGO-App-Vault"
    / "engine2-g2041-gold"
    / "g2041-gold-full.zip"
)
G2041 = Path(os.environ.get("BGLX_G2041", DEFAULT_G2041))
EXAMPLES = REPO / "examples"


def find_lua() -> str | None:
    env = os.environ.get("BGLX_LUA")
    if env and Path(env).exists():
        return env
    for name in ("lua5.3", "lua53", "lua"):
        path = shutil.which(name)
        if path:
            return path
    # The analysis workspace ships a Lua 5.3 build next to the game notes.
    local = (
        REPO.parent
        / "bg-work"
        / "decompiler"
        / "lua53"
        / "lua53"
    )
    if local.exists():
        return str(local)
    return None


@unittest.skipUnless(G2041.exists(), f"g2041 package not found: {G2041}")
class G2041PackageTests(unittest.TestCase):
    def test_inject_boot_and_verify(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            tmp_path = Path(tmp)
            source = tmp_path / "g2041.zip"
            shutil.copy2(G2041, source)

            with zipfile.ZipFile(source) as zf:
                before = {
                    "lua/main.lua": zf.read("lua/main.lua"),
                    "lua/script_client/main.lua": zf.read("lua/script_client/main.lua"),
                    "setting.json": zf.read("setting.json"),
                }

            out = tmp_path / "g2041-bglx.zip"
            result = inject(
                source,
                out,
                scripts=[EXAMPLES / "hello.lua", EXAMPLES / "toggle.lua"],
            )
            self.assertEqual(result.game_id, "g2041")

            with zipfile.ZipFile(out) as zf:
                names = zf.namelist()
                for name in (
                    "lua/client/bglx/init.lua",
                    "lua/client/bglx/core.lua",
                    "lua/client/bglx/menu.lua",
                    "lua/client/bglx/scripts/hello.lua",
                    "lua/client/bglx/scripts/toggle.lua",
                    "lua/client/bglx/scripts/index.lua",
                ):
                    self.assertIn(name, names)

                for name, original in before.items():
                    self.assertEqual(zf.read(name), original, f"changed {name}")

                checksums = zf.read("checksums.md5").decode()
                self.assertIn("lua/client/bglx/core.lua", checksums)

            errors, warnings = verify(out)
            self.assertEqual(errors, [], warnings)

            lua = find_lua()
            if not lua:
                self.skipTest("no Lua 5.3 binary available (set BGLX_LUA)")

            extract = tmp_path / "extract"
            with zipfile.ZipFile(out) as zf:
                for name in zf.namelist():
                    if name.startswith("lua/"):
                        zf.extract(name, extract)

            proc = subprocess.run(
                [
                    lua,
                    str(REPO / "tests" / "test_injected_g2041.lua"),
                    str(extract / "lua"),
                    str(REPO),
                ],
                capture_output=True,
                text=True,
            )
            self.assertEqual(proc.returncode, 0, proc.stdout + proc.stderr)
            self.assertIn("0 failed", proc.stdout)

    def test_list_and_eject_real_package(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            tmp_path = Path(tmp)
            source = tmp_path / "g2041.zip"
            shutil.copy2(G2041, source)
            result = inject(source, tmp_path / "out.zip", scripts=[EXAMPLES / "hello.lua"])
            from bglx.pack import list_info

            info = list_info(result.output)
            self.assertEqual(info["game"], "g2041")
            self.assertEqual(info["scripts"], ["hello"])


if __name__ == "__main__":
    unittest.main()
