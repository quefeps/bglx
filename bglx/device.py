"""Small adb helper for installing a patched game package.

This is intentionally thin. It backs up the current zip once, pushes the new
one and prints the restore command. It does not force-stop or launch the game.
"""

from __future__ import annotations

import shlex
import shutil
import subprocess
from dataclasses import dataclass
from pathlib import Path

PACKAGE_IDS = (
    "com.sandboxol.blockymods.channel.official",
    "com.sandboxol.blockymods",
)


class DeviceError(RuntimeError):
    pass


@dataclass
class InstallPlan:
    adb: str
    serial: str | None
    game_id: str
    package_id: str
    remote_path: str
    commands: list[list[str]]

    def display(self) -> str:
        return "\n".join(" ".join(shlex.quote(part) for part in command) for command in self.commands)


def remote_zip(game_id: str, package_id: str) -> str:
    return (
        f"/sdcard/Android/data/{package_id}/files/Download/SandboxOL/"
        f"BlockManv2/map_temp/{game_id}/{game_id}.zip"
    )


def remote_scripts(game_id: str, package_id: str) -> str:
    return (
        f"/sdcard/Android/data/{package_id}/files/Download/SandboxOL/"
        f"BlockManv2/map_temp/{game_id}/bglx/scripts"
    )


def build_plan(
    local_zip: Path,
    game_id: str,
    package_id: str,
    adb: str = "adb",
    serial: str | None = None,
    remote_path: str | None = None,
    backup: bool = True,
) -> InstallPlan:
    if package_id not in PACKAGE_IDS:
        raise DeviceError(f"unsupported package id: {package_id}")
    if not local_zip.exists():
        raise DeviceError(f"local zip does not exist: {local_zip}")

    path = remote_path or remote_zip(game_id, package_id)
    remote_dir = path.rsplit("/", 1)[0]
    prefix = [adb] + (["-s", serial] if serial else [])
    quoted = shlex.quote(path)
    commands = [
        prefix + ["shell", "mkdir -p " + shlex.quote(remote_dir)],
    ]
    if backup:
        commands.append(
            prefix
            + [
                "shell",
                f"if [ -f {quoted} ]; then cp -p {quoted} {quoted}.bglx-backup; fi",
            ]
        )
    commands.append(prefix + ["push", str(local_zip), path])
    return InstallPlan(
        adb=adb,
        serial=serial,
        game_id=game_id,
        package_id=package_id,
        remote_path=path,
        commands=commands,
    )


def execute_commands(commands: list[list[str]], adb_name: str = "adb", dry_run: bool = False) -> None:
    if dry_run:
        return
    adb = shutil.which(adb_name) if not Path(adb_name).is_absolute() else adb_name
    if not adb or not Path(adb).exists():
        raise DeviceError(f"adb not found: {adb_name}")

    for original in commands:
        command = list(original)
        if command[0] == adb_name:
            command[0] = adb
        proc = subprocess.run(command, capture_output=True, text=True)
        if proc.returncode != 0:
            detail = (proc.stderr or proc.stdout or "").strip()
            raise DeviceError(f"command failed ({proc.returncode}): {' '.join(command)}\n{detail}")


def execute_plan(plan: InstallPlan, dry_run: bool = False) -> None:
    execute_commands(plan.commands, plan.adb, dry_run=dry_run)


@dataclass
class PushScriptsPlan:
    adb: str
    serial: str | None
    game_id: str
    package_id: str
    remote_dir: str
    scripts: list[Path]
    commands: list[list[str]]

    def display(self) -> str:
        return "\n".join(" ".join(shlex.quote(part) for part in command) for command in self.commands)


def collect_scripts(entries: list[Path]) -> list[Path]:
    scripts: list[Path] = []
    for entry in entries:
        path = Path(entry)
        if path.is_dir():
            scripts.extend(sorted(p for p in path.glob("*.lua") if p.is_file()))
        elif path.is_file():
            scripts.append(path)
        else:
            raise DeviceError(f"script not found: {path}")
    return scripts


def build_push_scripts_plan(
    scripts: list[Path],
    game_id: str,
    package_id: str,
    adb: str = "adb",
    serial: str | None = None,
    remote_dir: str | None = None,
) -> PushScriptsPlan:
    if package_id not in PACKAGE_IDS:
        raise DeviceError(f"unsupported package id: {package_id}")
    files = collect_scripts(scripts)
    if not files:
        raise DeviceError("no .lua scripts to push")
    path = remote_dir or remote_scripts(game_id, package_id)
    prefix = [adb] + (["-s", serial] if serial else [])
    commands = [prefix + ["shell", "mkdir -p " + shlex.quote(path)]]
    for file in files:
        commands.append(prefix + ["push", str(file), path + "/" + file.name])
    return PushScriptsPlan(
        adb=adb,
        serial=serial,
        game_id=game_id,
        package_id=package_id,
        remote_dir=path,
        scripts=files,
        commands=commands,
    )
