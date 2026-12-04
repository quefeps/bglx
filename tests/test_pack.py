from __future__ import annotations

import hashlib
import subprocess
import sys
import tempfile
import unittest
import zipfile
from pathlib import Path

from bglx.pack import eject, inject, list_info, verify

REPO = Path(__file__).resolve().parents[1]
EXAMPLES = REPO / "examples"


def md5(data: bytes) -> str:
    return hashlib.md5(data).hexdigest()


def make_package(path: Path) -> dict[str, bytes]:
    files = {
        "lua/main.lua": b'require("script_client.main")\n',
        "lua/script_client/main.lua": b"return true\n",
        "setting.json": b'{"name":"test"}\n',
        "asset/readme.txt": b"hello\n",
    }
    files["checksums.md5"] = (
        f"{md5(files['lua/main.lua'])} *lua/main.lua\n"
        f"{md5(files['setting.json'])} *setting.json\n"
    ).encode()
    with zipfile.ZipFile(path, "w", compression=zipfile.ZIP_DEFLATED) as zf:
        for name, data in files.items():
            zf.writestr(name, data)
    return files


class PackTests(unittest.TestCase):
    def test_inject_verify_eject(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            tmp_path = Path(tmp)
            source = tmp_path / "g2052.zip"
            original = make_package(source)
            before = hashlib.sha256(source.read_bytes()).hexdigest()

            result = inject(
                source,
                tmp_path / "g2052-bglx.zip",
                scripts=[EXAMPLES / "hello.lua", EXAMPLES / "toggle.lua"],
            )
            self.assertEqual(result.game_id, "g2052")
            self.assertTrue(result.output.exists())
            self.assertEqual(hashlib.sha256(source.read_bytes()).hexdigest(), before)

            with zipfile.ZipFile(result.output) as zf:
                names = zf.namelist()
                self.assertIn("plugin/bglx/lua/main.lua", names)
                self.assertIn("plugin/bglx/lua/client/bglx/init.lua", names)
                self.assertIn("plugin/bglx/lua/client/bglx/core.lua", names)
                self.assertIn("plugin/bglx/lua/client/bglx/scripts/hello.lua", names)
                self.assertIn("plugin/bglx/lua/client/bglx/scripts/toggle.lua", names)
                index = zf.read("plugin/bglx/lua/client/bglx/scripts/index.lua").decode()
                self.assertIn("hello", index)
                self.assertIn("toggle", index)
                build = zf.read("plugin/bglx/lua/client/bglx/build.lua").decode()
                self.assertIn('game = "g2052"', build)
                self.assertIn('vector = "plugin"', build)
                self.assertEqual(zf.read("lua/main.lua"), original["lua/main.lua"])

                checksums = zf.read("checksums.md5").decode()
                for name in names:
                    if name.startswith("plugin/bglx/") and not name.endswith("/"):
                        self.assertIn(f"{md5(zf.read(name))} *{name}", checksums)

            errors, warnings = verify(result.output)
            self.assertEqual(errors, [], warnings)

            info = list_info(result.output)
            self.assertEqual(info["game"], "g2052")
            self.assertEqual(info["mode"], "plugin")
            self.assertEqual(info["version"], "0.1.0")
            self.assertEqual(info["scripts"], ["hello", "toggle"])

            clean = eject(result.output, tmp_path / "clean.zip")
            with zipfile.ZipFile(clean) as zf:
                self.assertFalse(any(n.startswith("plugin/bglx/") for n in zf.namelist()))
                self.assertTrue(any(n.startswith("plugin/bglx/") for n in names))

    def test_reinject_replaces_scripts_and_checksums(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            tmp_path = Path(tmp)
            source = tmp_path / "g2041.zip"
            make_package(source)

            first = inject(source, tmp_path / "one.zip", scripts=[EXAMPLES / "hello.lua"])
            second = inject(
                first.output,
                tmp_path / "two.zip",
                scripts=[EXAMPLES / "packet.lua"],
                force=True,
            )
            self.assertEqual(second.scripts, ["packet"])
            with zipfile.ZipFile(second.output) as zf:
                checksums = zf.read("checksums.md5").decode()
                # hello.lua was removed from the runtime, and its checksum line
                # should be gone with it.
                self.assertNotIn("scripts/hello.lua", checksums)
                self.assertEqual(checksums.count("plugin/bglx/lua/client/bglx/scripts/index.lua"), 1)
                index = zf.read("plugin/bglx/lua/client/bglx/scripts/index.lua").decode()
                self.assertIn("packet", index)
                self.assertNotIn("hello", index)
            errors, _ = verify(second.output)
            self.assertEqual(errors, [])

    def test_client_mode_and_mode_switch(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            tmp_path = Path(tmp)
            source = tmp_path / "g2052.zip"
            make_package(source)

            plugin = inject(source, tmp_path / "plugin.zip", scripts=[EXAMPLES / "hello.lua"])
            client = inject(
                plugin.output,
                tmp_path / "client.zip",
                scripts=[EXAMPLES / "hello.lua"],
                mode="client",
                force=True,
            )
            with zipfile.ZipFile(client.output) as zf:
                names = zf.namelist()
                self.assertIn("lua/client/bglx/init.lua", names)
                self.assertIn("lua/client/bglx/scripts/hello.lua", names)
                self.assertFalse(any(n.startswith("plugin/bglx/") for n in names))
                self.assertTrue(any(n.startswith("plugin/bglx/") for n in zipfile.ZipFile(plugin.output).namelist()))
            errors, _ = verify(client.output)
            self.assertEqual(errors, [])
            info = list_info(client.output)
            self.assertEqual(info["mode"], "client")

    def test_premade_template_folder(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            tmp_path = Path(tmp)
            source = tmp_path / "g2052.zip"
            make_package(source)
            result = inject(
                source,
                tmp_path / "premade.zip",
                scripts=[REPO / "premade" / "template"],
            )
            self.assertEqual(result.scripts, ["init"])
            errors, _ = verify(result.output)
            self.assertEqual(errors, [])

    def test_rejects_non_engine2(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / "plain.zip"
            with zipfile.ZipFile(path, "w") as zf:
                zf.writestr("readme.txt", "not a game")
            with self.assertRaises(Exception):
                inject(path)

    def test_cli(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            tmp_path = Path(tmp)
            source = tmp_path / "g2052.zip"
            make_package(source)
            out = tmp_path / "out.zip"
            proc = subprocess.run(
                [
                    sys.executable,
                    "-m",
                    "bglx",
                    "inject",
                    str(source),
                    "-o",
                    str(out),
                    "--script",
                    str(EXAMPLES / "hello.lua"),
                ],
                cwd=REPO,
                capture_output=True,
                text=True,
            )
            self.assertEqual(proc.returncode, 0, proc.stderr)
            self.assertIn("g2052", proc.stdout)
            self.assertIn("checksum", proc.stdout)

            proc = subprocess.run(
                [sys.executable, "-m", "bglx", "verify", str(out)],
                cwd=REPO,
                capture_output=True,
                text=True,
            )
            self.assertEqual(proc.returncode, 0, proc.stderr)
            self.assertIn("ok", proc.stdout)

            proc = subprocess.run(
                [sys.executable, "-m", "bglx", "list", str(out)],
                cwd=REPO,
                capture_output=True,
                text=True,
            )
            self.assertEqual(proc.returncode, 0, proc.stderr)
            self.assertIn("bglx      yes", proc.stdout)
            self.assertIn("hello", proc.stdout)


if __name__ == "__main__":
    unittest.main()
