"""Read-only compatibility audit for engine2 packages.

The audit answers one question: can this zip take a bglx plugin layout, and what
kind of engine2 pack is it? It does not need the game to run.
"""

from __future__ import annotations

import json
import tempfile
import zipfile
from pathlib import Path

from .errors import PackError
from .pack import infer_game_id, inject, is_engine2, verify

# From engine2-packs/01 Runtime Archetypes.md.
ARCHETYPES = {
    "bts": {"g20151434", "g20164923", "g20368480", "g20471460", "g20555652", "g2361482g"},
    "hybrid": {"g20019902", "g2020", "g2021", "g2030", "g2038"},
    "module": {
        "g2033", "g2046", "g2049", "g2050", "g2052", "g2053",
        "g2060", "g2061", "g2063", "g2065", "g2066", "g2069",
    },
    "lua-first": {"g2036", "g2037", "g2041", "g2042", "g2044"},
    "minimal": {"g20543283", "g20551240", "g2251215g"},
}
CUSTOM_DISPATCH = {"g20543283", "g20551240", "g2251215g"}


def _archetype(game_id: str, lua: int, bts: int, modules: int) -> str:
    for name, ids in ARCHETYPES.items():
        if game_id in ids:
            return name
    if lua == 0 and bts > 0:
        return "bts"
    if modules > 0:
        return "module"
    if bts > 0:
        return "hybrid"
    if lua <= 60:
        return "minimal"
    if lua:
        return "lua-first"
    return "unknown"


def _entry_kind(blob: bytes | None) -> str:
    if not blob:
        return "none"
    return "bytecode" if blob.startswith(b"\x1bLua") else "source"


def audit_package(path: Path, game_id: str | None = None, inject_check: bool = False) -> dict:
    path = Path(path)
    if not zipfile.is_zipfile(path):
        raise PackError(f"not a zip file: {path}")
    if game_id is None:
        game_id = infer_game_id(path)
        # The zips live in directories named after the game. Prefer that when
        # the file name is an opaque editor hash.
        parent = path.parent.name
        if parent.startswith("g"):
            game_id = parent

    with zipfile.ZipFile(path) as zf:
        names = zf.namelist()
        name_set = set(names)
        setting = {}
        if "setting.json" in name_set:
            try:
                setting = json.loads(zf.read("setting.json").decode("utf-8", "ignore"))
            except ValueError:
                setting = {}
        lua_names = [n for n in names if n.endswith(".lua")]
        lua_main = zf.read("lua/main.lua") if "lua/main.lua" in name_set else None
        lua_bytecode = 0
        for name in lua_names:
            if zf.read(name)[:4] == b"\x1bLua":
                lua_bytecode += 1
        bts_count = sum(1 for n in names if n.endswith(".bts"))
        module_names = sorted(
            {
                n.split("/")[1]
                for n in names
                if n.startswith("modules/") and len(n.split("/")) > 2 and n.split("/")[2].endswith(".lua")
            }
        )
        plugin_dirs = sorted(
            {
                n.split("/")[1]
                for n in names
                if n.startswith("plugin/") and len(n.split("/")) > 2 and n.split("/")[1]
            }
        )
        lua_client = any(n.startswith("lua/client/") for n in names)
        has_checksums = "checksums.md5" in name_set
        has_all_configs = "all_configs.lbc" in name_set

    plugins_cfg = setting.get("plugins") if isinstance(setting, dict) else None
    if not isinstance(plugins_cfg, list):
        plugins_cfg = []
    modules = max(len(module_names), len({str(p) for p in plugins_cfg}))
    archetype = _archetype(game_id, len(lua_names), bts_count, modules)
    warnings: list[str] = []
    if not lua_main:
        warnings.append("no lua/main.lua")
    if not plugin_dirs:
        warnings.append("no plugin/ directory")
    if not has_checksums:
        warnings.append("no checksums.md5")

    result = {
        "game": game_id,
        "file": str(path),
        "engine2": is_engine2(names),
        "archetype": archetype,
        "entry": _entry_kind(lua_main),
        "lua": len(lua_names),
        "lua_bytecode": lua_bytecode,
        "lua_source": len(lua_names) - lua_bytecode,
        "bts": bts_count,
        "modules": modules,
        "module_names": module_names,
        "plugins_cfg": plugins_cfg,
        "plugin_dirs": len(plugin_dirs),
        "lua_client": lua_client,
        "checksums": has_checksums,
        "all_configs": has_all_configs,
        "custom_dispatch": game_id in CUSTOM_DISPATCH,
        "warnings": warnings,
    }

    if inject_check:
        with tempfile.TemporaryDirectory() as tmp:
            out = Path(tmp) / (path.stem + "-bglx.zip")
            try:
                inject(path, out, game_id=game_id)
                errors, verify_warnings = verify(out)
                result["inject"] = {
                    "ok": not errors,
                    "errors": errors,
                    "warnings": verify_warnings,
                }
            except Exception as exc:  # noqa: BLE001 - report, do not fail the audit
                result["inject"] = {"ok": False, "errors": [str(exc)], "warnings": []}

    return result


def audit_directory(directory: Path, inject_check: bool = False) -> list[dict]:
    directory = Path(directory)
    results = []
    paths = sorted(directory.glob("*.zip")) + sorted(directory.glob("*/[!.]*.zip"))
    for path in paths:
        try:
            results.append(audit_package(path, inject_check=inject_check))
        except Exception as exc:  # noqa: BLE001 - one bad zip must not stop the scan
            results.append(
                {
                    "game": path.parent.name,
                    "file": str(path),
                    "engine2": False,
                    "archetype": "unknown",
                    "errors": [str(exc)],
                }
            )
    return results
