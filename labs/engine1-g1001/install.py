#!/usr/bin/env python3
"""Install a patched g1001 game plugin and the external probe.

The app-private game directory needs root. The script stages files in
`/sdcard/Download/g1001-bglx/`, then uses `su -c` to install them with backups.
Use `--dry-run` to inspect every command first.

This script only replaces the game's `res.pack` and `sandboxol`. It does not
touch the map ZIP, the shared appres, or any other game.
"""

from __future__ import annotations

import argparse
import shlex
import subprocess
import sys
import tempfile
import zipfile
from pathlib import Path

DEFAULT_PACKAGE = "com.sandboxol.blockymods.channel.official"
DEFAULT_GAME = "g1001"
STAGE_DIR = "/sdcard/Download/g1001-bglx"


def _adb(adb: str, serial: str | None) -> list[str]:
    command = shlex.split(adb)
    if serial:
        command += ["-s", serial]
    return command


def _run(command: list[str], dry_run: bool) -> None:
    print(" ".join(shlex.quote(part) for part in command))
    if dry_run:
        return
    result = subprocess.run(command, text=True)
    if result.returncode != 0:
        raise SystemExit(f"command failed ({result.returncode}): {' '.join(command)}")


def _shell(adb: str, serial: str | None, script: str, dry_run: bool) -> None:
    _run(_adb(adb, serial) + ["shell", script], dry_run)


def _root_shell(adb: str, serial: str | None, script: str, dry_run: bool) -> None:
    quoted = shlex.quote(script)
    _shell(adb, serial, f"su -c {quoted}", dry_run)


def install(
    patched: Path,
    probe: Path,
    adb: str,
    serial: str | None,
    package: str,
    game: str,
    dry_run: bool,
    backup: bool,
) -> None:
    patched = patched.resolve()
    probe = probe.resolve()
    if not patched.is_file():
        raise SystemExit(f"patched plugin not found: {patched}")
    if not probe.is_file():
        raise SystemExit(f"probe not found: {probe}")

    game_dir = f"/data/user/0/{package}/app_resources/Media/Scripts/Game/{game}"
    external_dir = (
        f"/sdcard/Android/data/{package}/files/bglx/engine1/{game}"
    )
    remote_res = f"{game_dir}/res.pack"
    remote_sand = f"{game_dir}/sandboxol"

    print(f"package   {package}")
    print(f"game      {game}")
    print(f"game dir  {game_dir}")
    print(f"probe dir {external_dir}")
    print()

    _shell(adb, serial, f"mkdir -p {shlex.quote(STAGE_DIR)}", dry_run)
    _shell(adb, serial, f"mkdir -p {shlex.quote(external_dir)}", dry_run)

    with tempfile.TemporaryDirectory(prefix="g1001-install-") as temp_dir:
        temp = Path(temp_dir)
        with zipfile.ZipFile(patched) as archive:
            for name in ("res.pack", "sandboxol"):
                if name not in archive.namelist():
                    raise SystemExit(f"patched plugin has no {name}")
                (temp / name).write_bytes(archive.read(name))
                _run(
                    _adb(adb, serial)
                    + ["push", str(temp / name), f"{STAGE_DIR}/{name}"],
                    dry_run,
                )

    _run(_adb(adb, serial) + ["push", str(probe), f"{STAGE_DIR}/probe.lua"], dry_run)

    backup_commands = []
    if backup:
        backup_commands = [
            f"if [ -f {shlex.quote(remote_res)} ]; then cp -p {shlex.quote(remote_res)} {shlex.quote(remote_res)}.bglx-backup; fi",
            f"if [ -f {shlex.quote(remote_sand)} ]; then cp -p {shlex.quote(remote_sand)} {shlex.quote(remote_sand)}.bglx-backup; fi",
        ]
    install_script = " && ".join(
        [f"mkdir -p {shlex.quote(game_dir)}"]
        + backup_commands
        + [
            f"cp -f {shlex.quote(STAGE_DIR + '/res.pack')} {shlex.quote(remote_res)}",
            f"cp -f {shlex.quote(STAGE_DIR + '/sandboxol')} {shlex.quote(remote_sand)}",
            f"cp -f {shlex.quote(STAGE_DIR + '/probe.lua')} {shlex.quote(external_dir + '/probe.lua')}",
            f"chmod 600 {shlex.quote(external_dir + '/probe.lua')}",
        ]
    )
    _root_shell(adb, serial, install_script, dry_run)

    print()
    if dry_run:
        print("dry run only")
    else:
        print("installed")
        print("restart the app, enter a g1001 room, and watch:")
        print("  adb logcat | grep -E 'bglx-e1|Lua'")


def restore(
    adb: str,
    serial: str | None,
    package: str,
    game: str,
    dry_run: bool,
) -> None:
    game_dir = f"/data/user/0/{package}/app_resources/Media/Scripts/Game/{game}"
    script = " && ".join(
        [
            f"cp -p {shlex.quote(game_dir + '/res.pack.bglx-backup')} {shlex.quote(game_dir + '/res.pack')}",
            f"cp -p {shlex.quote(game_dir + '/sandboxol.bglx-backup')} {shlex.quote(game_dir + '/sandboxol')}",
        ]
    )
    _root_shell(adb, serial, script, dry_run)
    print("restored" if not dry_run else "restore dry run")


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--patched", type=Path, required=False, help="patched plugin.zip")
    parser.add_argument("--probe", type=Path, default=Path(__file__).with_name("probe.lua"))
    parser.add_argument("--adb", default="adb")
    parser.add_argument("--serial")
    parser.add_argument("--package", default=DEFAULT_PACKAGE)
    parser.add_argument("--game", default=DEFAULT_GAME)
    parser.add_argument("--no-backup", action="store_true")
    parser.add_argument("--dry-run", action="store_true")
    parser.add_argument("--restore", action="store_true", help="restore the .bglx-backup files")
    args = parser.parse_args(argv)

    if args.restore:
        restore(args.adb, args.serial, args.package, args.game, args.dry_run)
        return 0
    if not args.patched:
        parser.error("--patched is required unless --restore is used")
    install(
        args.patched,
        args.probe,
        args.adb,
        args.serial,
        args.package,
        args.game,
        args.dry_run,
        not args.no_backup,
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
