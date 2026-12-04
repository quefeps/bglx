"""End-to-end checks against the real Anime All Star (g2041) package.

The zip lives in the sibling BlockmanGO-App-Vault workspace; the test is skipped
when that repo is not around (for example on a clean clone).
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
    local = REPO.parent / "bg-work" / "decompiler" / "lua53" / "lua53"
    if local.exists():
        return str(local)
    return None


def extract_paths(package: Path, target: Path) -> tuple[Path, Path]:
    """Extract lua/ and plugin/bglx/, return (package root, bglx lua root)."""
    with zipfile.ZipFile(package) as zf:
        for name in zf.namelist():
            if name.startswith("lua/") or name.startswith("plugin/bglx/"):
                zf.extract(name, target)
    return target, target / "plugin" / "bglx" / "lua"


@unittest.skipUnless(G2041.exists(), f"g2041 package not found: {G2041}")
class G2041PackageTests(unittest.TestCase):
    def _boot(self, package: Path, mode: str, tmp_path: Path) -> None:
        lua = find_lua()
        if not lua:
            self.skipTest("no Lua 5.3 binary available (set BGLX_LUA)")

        game_root, plugin_root = extract_paths(package, tmp_path / "extract")
        lua_root = plugin_root if mode == "plugin" else game_root / "lua"
        proc = subprocess.run(
            [
                lua,
                str(REPO / "tests" / "test_injected_g2041.lua"),
                str(lua_root),
                str(REPO),
                mode,
                str(game_root),
                "g2041",
            ],
            capture_output=True,
            text=True,
        )
        self.assertEqual(proc.returncode, 0, proc.stdout + proc.stderr)
        self.assertIn("0 failed", proc.stdout)

    def test_plugin_mode_inject_and_boot(self) -> None:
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
            self.assertEqual(result.mode, "plugin")

            with zipfile.ZipFile(out) as zf:
                names = zf.namelist()
                for name in (
                    "plugin/bglx/lua/main.lua",
                    "plugin/bglx/lua/client/bglx/init.lua",
                    "plugin/bglx/lua/client/bglx/core.lua",
                    "plugin/bglx/lua/client/bglx/menu.lua",
                    "plugin/bglx/lua/client/bglx/scripts/hello.lua",
                    "plugin/bglx/lua/client/bglx/scripts/toggle.lua",
                    "plugin/bglx/lua/client/bglx/scripts/index.lua",
                ):
                    self.assertIn(name, names)

                for name, original in before.items():
                    self.assertEqual(zf.read(name), original, f"changed {name}")

                checksums = zf.read("checksums.md5").decode()
                self.assertIn("plugin/bglx/lua/client/bglx/core.lua", checksums)

            errors, warnings = verify(out)
            self.assertEqual(errors, [], warnings)
            info = list_info(out)
            self.assertEqual(info["mode"], "plugin")
            self.assertEqual(info["game"], "g2041")
            self.assertEqual(info["scripts"], ["hello", "toggle"])

            self._boot(out, "plugin", tmp_path)

    def test_client_mode_boot(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            tmp_path = Path(tmp)
            source = tmp_path / "g2041.zip"
            shutil.copy2(G2041, source)
            out = tmp_path / "g2041-client.zip"
            result = inject(
                source,
                out,
                scripts=[EXAMPLES / "hello.lua", EXAMPLES / "toggle.lua"],
                mode="client",
            )
            self.assertEqual(result.mode, "client")
            with zipfile.ZipFile(out) as zf:
                names = zf.namelist()
                self.assertIn("lua/client/bglx/init.lua", names)
                self.assertFalse(any(n.startswith("plugin/bglx/") for n in names))
            errors, warnings = verify(out)
            self.assertEqual(errors, [], warnings)
            self._boot(out, "client", tmp_path)


if __name__ == "__main__":
    unittest.main()
