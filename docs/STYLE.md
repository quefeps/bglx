# Style guide

BGLX has two languages and one rule: make the next reader's job easy.

## Names

### Python

| Kind | Style | Example |
|---|---|---|
| module | lower snake case | `device.py` |
| class | PascalCase | `InstallPlan` |
| exception | PascalCase + `Error` | `PackError` |
| function / variable | lower snake case | `build_plan`, `remote_path` |
| constant | UPPER_SNAKE | `PACKAGE_IDS` |
| private helper | leading underscore | `_read_entries` |
| boolean | `is_`, `has_`, `can_` | `is_engine2`, `has_checksums` |

Use the same word for the same concept. A package is a `package`, not sometimes
a `zip`, a `map` and an `archive`. A result is a `result`, not an `info` and then
an `out`.

### Lua

| Kind | Style | Example |
|---|---|---|
| module table | local `M` or a named local table | `local M = {}` |
| public function | `M.verb_noun` | `M.set_visible` |
| local helper | lower snake case | `local function trim_old()` |
| constructor | `new` in the class name | `CBasePlayer:new()` |
| constant | UPPER_SNAKE | `MAX_LINES` |
| event name | lower snake case, dot-separated | `executor.ran` |

Do not invent a second name for an existing concept. If the engine calls it
`sendPacket`, wrap it as `send_packet` and use that name everywhere in BGLX.

## Python shape

- Prefer small functions with one job.
- Keep IO at the edge. `pack.py` reads/writes files; `cli.py` prints; `device.py`
  builds command plans.
- Return data objects instead of printing from library code.
- Use `pathlib.Path`, not string path concatenation.
- Use `list[str]`, `dict[str, bytes]` and `X | None` with
  `from __future__ import annotations`.
- Catch an exception only when you can add context or recover. Do not silently
  swallow programming errors.
- Raise `PackError` for a user's bad archive and `DeviceError` for an unavailable
  adb/device; both share `BglxError`.
- Keep line length at 100 or less. `ruff` is configured in `pyproject.toml`.
- Use double quotes for strings, except when a single quote is clearly simpler.

## Lua shape

- Two-space indentation.
- `local` everything. The only intentional global in the runtime is `bglx`.
- Prefer early returns at the top of a function.
- Guard engine calls with `pcall` or `util.method`. A missing widget or timer
  should return `nil`/`false`, not abort the script.
- Return a handle from anything that installs a listener, timer or hook. The
  handle must expose `off()` or `cancel()`.
- Keep comments about *why*; the code says what.
- Do not use `goto` or Lua 5.4 syntax; the target is Lua 5.3.
- Do not read game ids in `core.lua`. Game-specific code belongs in
  `premade/<game>/`.
- If a module reads state from `_G`, name it explicitly (`rawget(_G, "bglx")`)
  instead of relying on a global lookup.

## Errors and user-facing text

- CLI messages are lowercase, direct and actionable:
  - `bglx: input and output must be different files`
  - `bglx: adb not found: adb`
- Do not print a Python traceback for a bad input.
- In Lua, `bglx.log` is quiet by default. Use `bglx.error` only for a real
  failure; do not use it as a progress bar.
- Include the game id or path in an error when it helps the user find the file.

## Data and configuration

- Prefer a dataclass over a bare dict for Python results and plans.
- Keep table keys in the same order in docs, code and tests.
- Do not hide a magic offset or a package path in the middle of a function; give
  it a named constant at the top of the module.
- Keep the default behaviour safe: no file writes, no network, no game calls
  until the user asks for them.

## Tests

- Test one reason for failure per test.
- Name a test after the behaviour, not the implementation.
- A skipped fixture is not a pass; print why it was skipped.
- For a new public API, add one positive test and one failure/degradation test.
- For a new packer path, round-trip the output and re-open it.

## Documentation

- Every public Python function gets a short docstring.
- Every public Lua API gets an entry in `docs/API.md`.
- A README must say what is verified live, what is only static, and what is not
  supported. Do not turn a static chain into a promise.
- Link to the deeper guide instead of pasting the whole engine tree into the
  README.

## Commits

Use a short prefix and a plain message:

```
packer: keep checksums in sync after re-inject
runtime: return a handle from every timer
docs: explain the plugin load order
premade: add g1001 chest probe
```

One logical change per commit. If a commit adds a feature and a workaround,
split them unless they cannot be tested separately.
