#!/usr/bin/env python3
"""Install a patched appres-g1001.zip and the external probe.

This replaces the per-game appres overlay, not the public `plugin.zip` and not
the map. The app-private path needs root, so the script stages files on
/sdcard and uses `su -c` to copy them with a backup.
"""

from __future__ import annotations

import argparse
import shlex
import subprocess
import zipfile
from pathlib import Path

DEFAULT_PACKAGE = "com.sandboxol.blockymods.channel.official"
STAGE = "/sdcard/Download/g1001-bglx"


def adb_cmd(adb: str, serial: str | None) -> list[str]:
    parts = shlex.split(adb)
    if serial:
        parts += ["-s", serial]
    return parts


def run(command: list[str], dry_run: bool) -> None:
    print(" ".join(shlex.quote(part) for part in command))
    if not dry_run:
        result = subprocess.run(command)
        if result.returncode:
            raise SystemExit(f"command failed: {' '.join(command)}")


def shell(adb: str, serial: str | None, command: str, dry_run: bool) -> None:
    run(adb_cmd(adb, serial) + ["shell", command], dry_run)


def root_shell(adb: str, serial: str | None, command: str, dry_run: bool) -> None:
    shell(adb, serial, "su -c " + shlex.quote(command), dry_run)


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--appres", type=Path, required=True, help="patched appres-g1001.zip")
    parser.add_argument("--probe", type=Path, default=Path(__file__).with_name("probe.lua"))
    parser.add_argument("--adb", default="adb")
    parser.add_argument("--serial")
    parser.add_argument("--package", default=DEFAULT_PACKAGE)
    parser.add_argument("--dry-run", action="store_true")
    parser.add_argument("--no-backup", action="store_true")
    parser.add_argument("--restore", action="store_true")
    args = parser.parse_args(argv)

    app_path = f"/data/user/0/{args.package}/app_resources/appres-g1001.zip"
    probe_dir = f"/sdcard/Android/data/{args.package}/files/bglx/engine1/g1001"
    probe_remote = f"{probe_dir}/probe.lua"
    stage_zip = f"{STAGE}/appres-g1001.zip"
    stage_probe = f"{STAGE}/probe.lua"

    if args.restore:
        root_shell(args.adb, args.serial,
                   f"cp -p {shlex.quote(app_path + '.bglx-backup')} {shlex.quote(app_path)}",
                   args.dry_run)
        print("restored" if not args.dry_run else "restore dry run")
        return 0

    if not args.appres.is_file():
        raise SystemExit(f"appres not found: {args.appres}")
    if not args.probe.is_file():
        raise SystemExit(f"probe not found: {args.probe}")
    with zipfile.ZipFile(args.appres) as archive:
        for name in ("Media/Scripts/Game/g1001/res.pack", "Media/Scripts/Game/g1001/sandboxol"):
            if name not in archive.namelist():
                raise SystemExit(f"not a g1001 appres zip: missing {name}")

    print(f"appres   {args.appres}")
    print(f"probe    {args.probe}")
    print(f"device   {app_path}")
    print(f"probe    {probe_remote}")
    print()

    shell(args.adb, args.serial, f"mkdir -p {shlex.quote(STAGE)}", args.dry_run)
    shell(args.adb, args.serial, f"mkdir -p {shlex.quote(probe_dir)}", args.dry_run)
    run(adb_cmd(args.adb, args.serial) + ["push", str(args.appres), stage_zip], args.dry_run)
    run(adb_cmd(args.adb, args.serial) + ["push", str(args.probe), stage_probe], args.dry_run)

    backup = "" if args.no_backup else (
        f"if [ -f {shlex.quote(app_path)} ]; then cp -p {shlex.quote(app_path)} {shlex.quote(app_path + '.bglx-backup')}; fi && "
    )
    command = (
        backup
        + f"cp -f {shlex.quote(stage_zip)} {shlex.quote(app_path)} && "
        + f"cp -f {shlex.quote(stage_probe)} {shlex.quote(probe_remote)} && "
        + f"chmod 600 {shlex.quote(probe_remote)}"
    )
    root_shell(args.adb, args.serial, command, args.dry_run)
    print()
    if args.dry_run:
        print("dry run only")
    else:
        print("installed; force-stop and relaunch the app, then enter g1001")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
