"""Run the real common/plugin_manager.lua against an injected mini package.

This is the closest offline proof of the injection chain. The engine source is
a local decompiled tree, so the test is skipped when it is not present.
"""

from __future__ import annotations

import os
import shutil
import subprocess
import tempfile
import unittest
import zipfile
from pathlib import Path

from bglx.pack import inject

REPO = Path(__file__).resolve().parents[1]
ENGINE_SRC_CANDIDATES = [
    Path(os.environ["BGLX_ENGINE_SRC"]) if os.environ.get("BGLX_ENGINE_SRC") else None,
    Path("/home/quefep/Downloads/Blockman-Go-archive-unpacked-2026-11-12")
    / "Blockman-Go"
    / "contents"
    / "Engine2"
    / "Media引擎资源发版-动态下载-G正式服"
    / "res"
    / "lua",
    Path("/tmp/opencode/engine2_src"),
    REPO.parent / "engine2_src",
]
ENGINE_SRC = next((p for p in ENGINE_SRC_CANDIDATES if p and (p / "common" / "plugin_manager.lua").exists()), None)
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


@unittest.skipUnless(ENGINE_SRC, "engine2 source with common/plugin_manager.lua not found")
class InjectionChainTests(unittest.TestCase):
    def test_real_plugin_manager_loads_bglx(self) -> None:
        lua = find_lua()
        if not lua:
            self.skipTest("no Lua 5.3 binary available (set BGLX_LUA)")

        with tempfile.TemporaryDirectory() as tmp:
            tmp_path = Path(tmp)
            source = tmp_path / "g2052.zip"
            with zipfile.ZipFile(source, "w", compression=zipfile.ZIP_DEFLATED) as zf:
                zf.writestr("setting.json", '{"plugins":[]}\n')
                zf.writestr(
                    "lua/main.lua",
                    'rawset(_G, "game_main_loaded", true)\n'
                    'rawset(_G, "game_main_saw_bglx", rawget(_G, "bglx") ~= nil)\n',
                )
                zf.writestr("plugin/myplugin/setting.json", "{}\n")

            package = tmp_path / "g2052-bglx.zip"
            inject(source, package, scripts=[EXAMPLES / "hello.lua"])
            game_root = tmp_path / "game"
            with zipfile.ZipFile(package) as zf:
                zf.extractall(game_root)

            proc = subprocess.run(
                [
                    lua,
                    str(REPO / "tests" / "test_real_plugin_manager.lua"),
                    str(game_root),
                    str(ENGINE_SRC),
                    str(REPO),
                ],
                capture_output=True,
                text=True,
            )
            self.assertEqual(proc.returncode, 0, proc.stdout + proc.stderr)
            self.assertIn("0 failed", proc.stdout)


if __name__ == "__main__":
    unittest.main()
