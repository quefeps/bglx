"""Command line front end for the bglx packer."""

from __future__ import annotations

import argparse
import sys
from pathlib import Path

from . import __version__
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
    inject_p.add_argument("--verbose", action="store_true", help="let the runtime log to Lib.log/print")
    inject_p.add_argument("--force", action="store_true", help="replace an existing bglx directory")

    verify_p = sub.add_parser("verify", help="check the bglx files and checksums")
    verify_p.add_argument("package", type=Path)

    list_p = sub.add_parser("list", help="show what is inside a package")
    list_p.add_argument("package", type=Path)

    eject_p = sub.add_parser("eject", help="remove bglx from a package")
    eject_p.add_argument("package", type=Path)
    eject_p.add_argument("-o", "--output", type=Path, help="output zip (default: <name>-clean.zip)")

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
    except PackError as exc:
        print(f"bglx: {exc}", file=sys.stderr)
        return 2
    except OSError as exc:
        print(f"bglx: {exc}", file=sys.stderr)
        return 2
    parser.print_help()
    return 2


if __name__ == "__main__":
    raise SystemExit(main())
