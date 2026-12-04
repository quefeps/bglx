-- External script runner.
--
-- The zip contains the loader once. After that, scripts can live in:
--
--   <game dir>/bglx/scripts/*.lua
--
-- where <game dir> is what Root.Instance():getGamePath() reports, normally
-- .../map_temp/<game>/. This is the part that makes bglx useful as an executor
-- instead of a one-shot zip packer: edit a file, call bglx.reload_external(),
-- and the runtime runs it again.
--
-- If lfs is unavailable, an index.txt with one file name per line is used.

local M = {}

local function normalize(path)
  if type(path) ~= "string" then return nil end
  path = path:gsub("\\", "/")
  if path == "" then return nil end
  if path:sub(-1) ~= "/" then path = path .. "/" end
  return path
end

local function game_dir()
  local ok, root = pcall(function()
    if Root and Root.Instance then return Root.Instance():getGamePath() end
  end)
  if ok then
    local path = normalize(root)
    if path then return path end
  end
  return nil
end

local function exists(path)
  local file = io.open(path, "r")
  if file then file:close(); return true end
  return false
end

local function read(path)
  local file = io.open(path, "rb")
  if not file then return nil, "open failed" end
  local data = file:read("*a")
  file:close()
  return data
end

local function lfs_module()
  local ok, lfs = pcall(require, "lfs")
  if ok and type(lfs) == "table" and type(lfs.dir) == "function" then return lfs end
  return nil
end

local function is_dir(path)
  local lfs = lfs_module()
  if lfs then
    local ok, mode = pcall(lfs.attributes, path, "mode")
    if ok and mode == "directory" then return true end
  end
  return exists(path .. "index.txt")
end

function M.scripts_dir()
  local bases = {}
  local root = game_dir()
  if root then bases[#bases + 1] = root end

  local game = rawget(_G, "bglx") and rawget(_G, "bglx").game or nil
  if game then
    for _, pkg in ipairs({
      "com.sandboxol.blockymods.channel.official",
      "com.sandboxol.blockymods",
    }) do
      bases[#bases + 1] = "/sdcard/Android/data/" .. pkg ..
        "/files/Download/SandboxOL/BlockManv2/map_temp/" .. game .. "/"
      bases[#bases + 1] = "/storage/emulated/0/Android/data/" .. pkg ..
        "/files/Download/SandboxOL/BlockManv2/map_temp/" .. game .. "/"
    end
  end

  local first
  for _, base in ipairs(bases) do
    local dir = base .. "bglx/scripts/"
    if not first then first = dir end
    if is_dir(dir) then return dir end
  end
  return first
end

local function index_names(dir)
  local names = {}
  local data = read(dir .. "index.txt")
  if not data then return names end
  for line in data:gmatch("[^\r\n]+") do
    line = line:gsub("^%s+", ""):gsub("%s+$", "")
    if line ~= "" and not line:match("^#") and line:match("%.lua$") and not line:find("..", 1, true) then
      names[#names + 1] = line
    end
  end
  return names
end

function M.list()
  local dir = M.scripts_dir()
  if not dir then return {} end
  local lfs = lfs_module()
  local names = {}
  if lfs then
    local ok = pcall(function()
      for entry in lfs.dir(dir) do
        if entry ~= "." and entry ~= ".." and entry:match("%.lua$") then
          names[#names + 1] = entry
        end
      end
    end)
    if not ok then names = {} end
  end
  if #names == 0 then
    names = index_names(dir)
  end
  table.sort(names)
  return names
end

function M.run(name, x)
  if type(name) ~= "string" or not name:match("^[%w_%-%.]+%.lua$") or name:find("..", 1, true) then
    return nil, "invalid script name"
  end
  local dir = M.scripts_dir()
  if not dir then return nil, "game dir not available" end
  local path = dir .. name
  local source, err = read(path)
  if not source then return nil, err end

  local was_loading = x and x._loading_external
  if x and not was_loading then x._loading_external = true end

  local env = setmetatable({}, { __index = _G })
  local chunk, load_err = load(source, "@bglx/scripts/" .. name, "bt", env)
  if not chunk then
    if x and not was_loading then x._loading_external = false end
    return nil, load_err
  end
  local ok, result = pcall(chunk)
  if x and not was_loading then x._loading_external = false end
  if not ok then
    if x then x.error("external script %s failed: %s", name, tostring(result)) end
    return nil, result
  end
  if x then x.log("external script %s loaded", name) end
  return result
end

function M.load_all(x)
  local names = M.list()
  local ok_count, fail_count = 0, 0
  if x then x._loading_external = true end
  for _, name in ipairs(names) do
    local result, err = M.run(name, x)
    if result ~= nil or err == nil then
      ok_count = ok_count + 1
    else
      fail_count = fail_count + 1
      if x then x.error("external script %s failed: %s", name, tostring(err)) end
    end
  end
  if x then
    x._loading_external = false
    x.log("external scripts: %d loaded, %d failed from %s", ok_count, fail_count, M.scripts_dir() or "?")
  end
  return ok_count, fail_count
end

function M.reload(x)
  if x and type(x.run_unload) == "function" then
    pcall(x.run_unload)
  end
  return M.load_all(x)
end

return M
