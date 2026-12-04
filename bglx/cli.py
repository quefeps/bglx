"""Command line front end for the bglx packer."""

from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path

from . import __version__
from .audit import audit_directory, audit_package
from .device import (
    PACKAGE_IDS,
    DeviceError,
    build_plan,
    build_push_scripts_plan,
    execute_commands,
    execute_plan,
)
from .pack import PackError, eject, inject, list_info, verify

INSTALL_HINT = (
    "copy the output over the game zip in:\n"
    "  .../files/Download/SandboxOL/BlockManv2/map_temp/{game}/{game}.zip\n"
    "  (the package id may be com.sandboxol.blockymods or "
    "com.sandboxol.blockymods.channel.official)"
)


def _parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        prog="bglx",
        description="Blockman GO Lua eXecutor - inject Lua scripts into engine2 map packages",
    )
    parser.add_argument("--version", action="version", version=f"bglx {__version__}")

    sub = parser.add_subparsers(dest="command", required=True)

    inject_p = sub.add_parser("inject", help="add bglx and scripts to a package")
    inject_p.add_argument("package", type=Path, help="engine2 .zip")
    inject_p.add_argument("-o", "--output", type=Path, help="output zip (default: <name>-bglx.zip)")
    inject_p.add_argument(
        "-s",
        "--script",
        type=Path,
        action="append",
        default=[],
        help="script file or directory; repeatable",
    )
    inject_p.add_argument("--game-id", help="game id used for the default install path (default: infer from filename)")
    inject_p.add_argument(
        "--mode",
        choices=("plugin", "client"),
        default="plugin",
        help="plugin = loaded by common.plugin_manager (default); client = lua/client/<name>/init.lua",
    )
    inject_p.add_argument("--no-menu", action="store_true", help="do not build the default panel")
    inject_p.add_argument("--no-external", action="store_true", help="do not scan the external bglx/scripts folder")
    inject_p.add_argument("--verbose", action="store_true", help="let the runtime log to Lib.log/print")
    inject_p.add_argument("--force", action="store_true", help="replace an existing bglx directory")

    verify_p = sub.add_parser("verify", help="check the bglx files and checksums")
    verify_p.add_argument("package", type=Path)

    list_p = sub.add_parser("list", help="show what is inside a package")
    list_p.add_argument("package", type=Path)

    eject_p = sub.add_parser("eject", help="remove bglx from a package")
    eject_p.add_argument("package", type=Path)
    eject_p.add_argument("-o", "--output", type=Path, help="output zip (default: <name>-clean.zip)")

    audit_p = sub.add_parser("audit", help="inspect one package or a folder of engine2 zips")
    audit_p.add_argument("package", type=Path, nargs="?")
    audit_p.add_argument("--all", dest="all_dir", type=Path, help="directory containing one subfolder per game")
    audit_p.add_argument("--game-id", help="override the inferred game id")
    audit_p.add_argument("--inject-check", action="store_true", help="also inject and verify a temporary copy")
    audit_p.add_argument("--json", action="store_true", help="print the full JSON result")

    install_p = sub.add_parser("install", help="inject and push to a connected Android device with adb")
    install_p.add_argument("package", type=Path, help="engine2 .zip")
    install_p.add_argument("-o", "--output", type=Path, help="local output zip")
    install_p.add_argument("-s", "--script", type=Path, action="append", default=[], help="script file or directory")
    install_p.add_argument("--game-id", help="game id used in the remote path")
    install_p.add_argument("--mode", choices=("plugin", "client"), default="plugin")
    install_p.add_argument("--no-menu", action="store_true")
    install_p.add_argument("--no-external", action="store_true")
    install_p.add_argument("--verbose", action="store_true")
    install_p.add_argument("--force", action="store_true")
    install_p.add_argument("--adb", default="adb", help="adb binary")
    install_p.add_argument("--serial", help="adb serial")
    install_p.add_argument("--package-id", choices=PACKAGE_IDS, default=PACKAGE_IDS[0])
    install_p.add_argument("--remote-path", help="override the full remote zip path")
    install_p.add_argument("--no-backup", action="store_true", help="do not copy the old zip to .bglx-backup")
    install_p.add_argument("--dry-run", action="store_true", help="print the adb commands only")

    push_p = sub.add_parser("push-scripts", help="push external Lua files to a game's bglx/scripts folder")
    push_p.add_argument("--game-id", required=True, help="game id, e.g. g2033")
    push_p.add_argument("-s", "--script", type=Path, action="append", default=[], help="file or directory")
    push_p.add_argument("--adb", default="adb")
    push_p.add_argument("--serial")
    push_p.add_argument("--package-id", choices=PACKAGE_IDS, default=PACKAGE_IDS[0])
    push_p.add_argument("--remote-dir", help="override the remote bglx/scripts directory")
    push_p.add_argument("--dry-run", action="store_true")

    return parser


def _cmd_inject(args: argparse.Namespace) -> int:
    result = inject(
        source=args.package,
        output=args.output,
        scripts=args.script,
        game_id=args.game_id,
        menu=not args.no_menu,
        verbose=args.verbose,
        force=args.force,
        mode=args.mode,
        external=not args.no_external,
    )
    print(f"bglx {__version__}")
    print(f"  in       {result.source}")
    print(f"  out      {result.output}")
    print(f"  game     {result.game_id}")
    print(f"  mode     {result.mode}")
    print(f"  scripts  {', '.join(result.scripts) if result.scripts else '(none)'}")
    print(f"  files    {len(result.added)} added, {len(result.replaced)} replaced")
    print(f"  sums     {result.checksums_updated} checksum entries refreshed")
    print()
    print(INSTALL_HINT.format(game=result.game_id))
    return 0


def _cmd_verify(args: argparse.Namespace) -> int:
    errors, warnings = verify(args.package)
    for warning in warnings:
        print(f"warning: {warning}")
    for error in errors:
        print(f"error: {error}")
    if errors:
        print(f"\n{len(errors)} problem(s)")
        return 1
    print("ok - bglx files are present and checksums match")
    return 0


def _cmd_list(args: argparse.Namespace) -> int:
    info = list_info(args.package)
    print(f"package   {args.package}")
    print(f"engine2   {'yes' if info['engine2'] else 'no'}")
    print(f"bglx      {'yes' if info['bglx'] else 'no'}")
    if info["bglx"]:
        print(f"mode      {info['mode']}")
        print(f"version   {info['version']}")
        print(f"game      {info['game']}")
        print(f"files     {info['files']}")
        scripts = info["scripts"] or []
        print(f"scripts   {', '.join(scripts) if scripts else '(none)'}")
    return 0


def _cmd_eject(args: argparse.Namespace) -> int:
    output = eject(args.package, args.output)
    print(f"wrote {output}")
    return 0


def _print_audit(row: dict) -> None:
    print(f"{row.get('game'):<12} {row.get('archetype', '?'):<10} "
          f"entry={row.get('entry', '?'):<8} lua={row.get('lua', 0):<4} "
          f"bts={row.get('bts', 0):<4} modules={row.get('modules', 0):<3} "
          f"plugin_dirs={row.get('plugin_dirs', 0)}")
    for warning in row.get("warnings", []):
        print(f"  warning: {warning}")
    merge = row.get("inject")
    if merge:
        print(f"  inject: {'ok' if merge.get('ok') else 'FAILED'}")
        for error in merge.get("errors", []):
            print(f"    {error}")


def _cmd_install(args: argparse.Namespace) -> int:
    result = inject(
        source=args.package,
        output=args.output,
        scripts=args.script,
        game_id=args.game_id,
        menu=not args.no_menu,
        verbose=args.verbose,
        force=args.force,
        mode=args.mode,
        external=not args.no_external,
    )
    plan = build_plan(
        result.output,
        result.game_id,
        args.package_id,
        adb=args.adb,
        serial=args.serial,
        remote_path=args.remote_path,
        backup=not args.no_backup,
    )
    print(f"bglx {__version__}")
    print(f"  out      {result.output}")
    print(f"  game     {result.game_id}")
    print(f"  mode     {result.mode}")
    print(f"  remote   {plan.remote_path}")
    if args.dry_run:
        print()
        print(plan.display())
        return 0
    execute_plan(plan, dry_run=False)
    print("pushed")
    print()
    print("restore with:")
    print(f"  {args.adb}" + (f" -s {args.serial}" if args.serial else "")
          + f" shell cp -p {plan.remote_path}.bglx-backup {plan.remote_path}")
    return 0


def _cmd_push_scripts(args: argparse.Namespace) -> int:
    plan = build_push_scripts_plan(
        args.script,
        args.game_id,
        args.package_id,
        adb=args.adb,
        serial=args.serial,
        remote_dir=args.remote_dir,
    )
    print(f"bglx {__version__}")
    print(f"  game     {plan.game_id}")
    print(f"  remote   {plan.remote_dir}")
    print(f"  scripts  {', '.join(path.name for path in plan.scripts)}")
    if args.dry_run:
        print()
        print(plan.display())
        return 0
    execute_commands(plan.commands, plan.adb)
    print("pushed")
    print()
    print("open the bglx executor panel and press reload all, or run a script from there")
    return 0


def _cmd_audit(args: argparse.Namespace) -> int:
    if args.all_dir:
        results = audit_directory(args.all_dir, inject_check=args.inject_check)
        if args.json:
            print(json.dumps(results, indent=2))
        else:
            print(f"audited {len(results)} package(s)")
            for row in results:
                _print_audit(row)
        return 0 if all(row.get("engine2") and row.get("inject", {}).get("ok", True) for row in results) else 1

    if not args.package:
        print("bglx audit: give a package or --all DIR", file=sys.stderr)
        return 2
    row = audit_package(args.package, game_id=args.game_id, inject_check=args.inject_check)
    if args.json:
        print(json.dumps(row, indent=2))
    else:
        _print_audit(row)
    return 0 if row.get("engine2") and row.get("inject", {}).get("ok", True) else 1


def main(argv: list[str] | None = None) -> int:
    parser = _parser()
    args = parser.parse_args(argv)
    try:
        if args.command == "inject":
            return _cmd_inject(args)
        if args.command == "verify":
            return _cmd_verify(args)
        if args.command == "list":
            return _cmd_list(args)
        if args.command == "eject":
            return _cmd_eject(args)
        if args.command == "audit":
            return _cmd_audit(args)
        if args.command == "install":
            return _cmd_install(args)
        if args.command == "push-scripts":
            return _cmd_push_scripts(args)
    except PackError as exc:
        print(f"bglx: {exc}", file=sys.stderr)
        return 2
    except (OSError, DeviceError) as exc:
        print(f"bglx: {exc}", file=sys.stderr)
        return 2
    parser.print_help()
    return 2


if __name__ == "__main__":
    raise SystemExit(main())
