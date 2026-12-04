#!/usr/bin/env python3
"""Build the Lua profile table from the engine2 pack analysis JSON.

Usage:
  python3 tools/build_profiles.py ../engine2-packs-work/analysis.json \
      bglx/runtime/client/bglx/profiles.lua
"""

from __future__ import annotations

import json
import sys
from pathlib import Path

# The clusters are from engine2-packs/01 Runtime Archetypes.md. A module count
# alone is not enough: g2041 has one incidental subscription module but is a
# Lua-first pack.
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


def archetype(game_id: str) -> str:
    for name, ids in ARCHETYPES.items():
        if game_id in ids:
            return name
    return "unknown"


def lua_string(value: str) -> str:
    escaped = (
        str(value)
        .replace("\\", "\\\\")
        .replace('"', '\\"')
        .replace("\n", "\\n")
        .replace("\r", "\\r")
        .replace("\t", "\\t")
    )
    return f'"{escaped}"'


def main() -> int:
    if len(sys.argv) != 3:
        print(__doc__)
        return 2
    source = Path(sys.argv[1])
    output = Path(sys.argv[2])
    data = json.loads(source.read_text())

    lines = [
        "-- Generated from engine2-packs-work/analysis.json.",
        "-- Regenerate with tools/build_profiles.py. Keep game ids out of core.lua.",
        "return {",
    ]
    for game_id in sorted(data):
        row = data[game_id]
        entry = "none" if not row.get("lua") else "bytecode" if row.get("byte") else "source"
        updated = (row.get("last_updated") or "")[:10]
        flags = []
        if game_id in CUSTOM_DISPATCH:
            flags.append("custom_dispatch")
        if row.get("is_editor_game"):
            flags.append("editor_template")
        lines.append("  %s = {" % game_id)
        lines.append("    title = %s," % lua_string(row.get("title") or game_id))
        lines.append("    archetype = %s," % lua_string(archetype(game_id)))
        lines.append("    entry = %s," % lua_string(entry))
        lines.append("    lua = %d," % int(row.get("lua") or 0))
        lines.append("    bts = %d," % int(row.get("bts") or 0))
        lines.append("    modules = %d," % int(row.get("modules") or 0))
        handlers = row.get("handler_count")
        if handlers is None:
            handlers = len(row.get("handlers") or [])
        lines.append("    handlers = %d," % int(handlers))
        plugin_dirs = row.get("plugin_dirs") or 0
        if not isinstance(plugin_dirs, int):
            plugin_dirs = len(plugin_dirs)
        lines.append("    plugin_dirs = %d," % int(plugin_dirs))
        lines.append("    updated = %s," % lua_string(updated))
        flags_text = ", ".join(lua_string(f) for f in flags)
        lines.append("    flags = { %s }," % flags_text if flags_text else "    flags = {},")
        lines.append("  },")
    lines.append("}")
    lines.append("")
    output.write_text("\n".join(lines))
    print(f"wrote {output} ({len(data)} profiles)")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
