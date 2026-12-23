-- Per-monitor workspaces follow the displays that are active, not the ports
-- that were plugged in last. When only one display is active, whether that is
-- the laptop alone or the external alone in clamshell, it owns workspaces 1-10.
-- When the laptop is active beside an external, the laptop keeps 1-10 and the
-- external takes 11-20, matching Omarchy's laptop-first block order.
--
-- Omarchy's default monitor-workspaces.lua pins blocks to physical monitors in
-- its state file forever, so docking a clamshell monitor gives it 11-20 and
-- undocking gives the laptop 11-20. This module replaces the reconcile and slot
-- lookup methods so the state file records only the active displays, numbered
-- from 0, and existing workspaces are moved or renumbered into each active
-- monitor's block without losing their windows.

local paths = require("default.hypr.paths")

local SLOTS = 10
local STATE_DIR = paths.state_home .. "/omarchy/monitors"
local STATE_FILE = STATE_DIR .. "/workspaces"
local MERGED_FILE = STATE_DIR .. "/workspaces-merged"

local M = o.workspaces
local original_identities = M.identities

local function regular(workspace)
  return workspace and not workspace.special and workspace.id and workspace.id > 0
end

local function block_of_id(id)
  return (id - 1) // SLOTS
end

local function internal(monitor)
  return monitor.name:match("^eDP") or monitor.name:match("^LVDS") or monitor.name:match("^DSI")
end

local function active_monitors(gone)
  local monitors = {}
  for _, monitor in ipairs(hl.get_monitors()) do
    if not monitor.is_mirror and monitor.name ~= gone then
      monitors[#monitors + 1] = monitor
    end
  end
  return monitors
end

-- Internal panel first so a laptop beside an external keeps 1-10, then the
-- remaining active displays in Hyprland's own id order.
local function blocks_for(monitors)
  local sorted = {}
  for _, monitor in ipairs(monitors) do
    sorted[#sorted + 1] = monitor
  end
  table.sort(sorted, function(left, right)
    if (internal(left) ~= nil) ~= (internal(right) ~= nil) then
      return internal(left) ~= nil
    end
    return (left.id or 0) < (right.id or 0)
  end)

  local blocks = {}
  for index, monitor in ipairs(sorted) do
    blocks[monitor.name] = index - 1
  end
  return blocks, sorted
end

local function read_file(path)
  local file = io.open(path, "r")
  if not file then
    return nil
  end
  local content = file:read("*a")
  file:close()
  return content
end

local function write_file(path, content)
  if read_file(path) == content then
    return
  end
  local file = io.open(path, "w")
  if not file then
    os.execute("mkdir -p " .. o.shell_quote(STATE_DIR))
    file = io.open(path, "w")
  end
  if file then
    file:write(content)
    file:close()
  end
end

local function write_state(monitors, blocks)
  local ok, identities = pcall(original_identities)
  if not ok or type(identities) ~= "table" then
    identities = {}
  end

  local rows = {}
  for _, monitor in ipairs(monitors) do
    local block = blocks[monitor.name] or 0
    local identity = identities[monitor.name] or monitor.description or monitor.name
    identity = tostring(identity):gsub("[\t\n]", " ")
    rows[#rows + 1] = { block = block, line = block .. "\t" .. monitor.name .. "\t" .. identity }
  end
  table.sort(rows, function(left, right) return left.block < right.block end)

  local lines = {}
  for _, row in ipairs(rows) do
    lines[#lines + 1] = row.line
  end
  local content = #lines > 0 and (table.concat(lines, "\n") .. "\n") or ""
  write_file(STATE_FILE, content)
  write_file(MERGED_FILE, "")
end

local function renumber(workspace, id)
  hl.dispatch(hl.dsp.workspace.change_id({ workspace = tostring(workspace.id), id = id }))
end

local function window_count(workspace)
  local list = hl.get_workspace_windows(workspace)
  local count = 0
  if list then
    for _ in pairs(list) do
      count = count + 1
    end
  end
  return count
end

-- Put a workspace into a monitor's block. Its old slot is kept when that id is
-- free or holds only an empty workspace; otherwise the first usable slot in the
-- block is taken. Nil when the block is full.
local function adopt(workspace, block)
  local source_windows = window_count(workspace)
  local wanted = block * SLOTS + (workspace.id - 1) % SLOTS + 1
  local candidates = { wanted }
  for slot = 1, SLOTS do
    candidates[#candidates + 1] = block * SLOTS + slot
  end

  for _, id in ipairs(candidates) do
    if id ~= workspace.id then
      local target = hl.get_workspace(id)
      if not target then
        renumber(workspace, id)
        return id
      elseif source_windows > 0 and window_count(target) == 0 then
        -- Keep the empty workspace (it may be one of the persistent strip) and
        -- move the windows into it. Its existing rules and layout stay put.
        local windows = hl.get_workspace_windows(workspace)
        local moved = 0
        if windows then
          for _, window in pairs(windows) do
            hl.dispatch(hl.dsp.window.move({
              workspace = tostring(id),
              follow = false,
              window = "address:" .. window.address,
            }))
            moved = moved + 1
          end
        end
        if moved > 0 then
          return id
        end
      end
    end
  end

  return nil
end

local function show(monitor, id)
  local workspace = hl.get_workspace(id)
  if workspace and workspace.monitor and workspace.monitor.name ~= monitor.name then
    hl.dispatch(hl.dsp.workspace.move({ workspace = tostring(id), monitor = monitor.name }))
    workspace = hl.get_workspace(id)
  end

  if workspace then
    monitor:set_workspace({ workspace = workspace.name })
  else
    hl.dispatch(hl.dsp.focus({ monitor = monitor.name }))
    hl.dispatch(hl.dsp.focus({ workspace = tostring(id) }))
  end
end

local function home_of(monitor, block)
  local best = nil
  for _, workspace in ipairs(hl.get_workspaces()) do
    if regular(workspace) and block_of_id(workspace.id) == block and workspace.monitor
      and workspace.monitor.name == monitor.name and (not best or workspace.id < best) then
      best = workspace.id
    end
  end
  return best or block * SLOTS + 1
end

local function settle(monitor, blocks)
  if not monitor then
    return
  end
  local block = blocks[monitor.name]
  if not block then
    return
  end
  local current = hl.get_monitor(monitor.name)
  if not current then
    return
  end
  local active = current.active_workspace
  if not (regular(active) and block_of_id(active.id) == block) then
    show(current, home_of(current, block))
  end
end

function M.workspace_id(monitor, slot)
  local blocks = blocks_for(active_monitors())
  local block = blocks[monitor.name] or 0
  return block * SLOTS + slot
end

local function action(fn, expression)
  o.bind_expressions[fn] = expression
  return fn
end

local function literal(value)
  if value == nil then
    return "nil"
  end
  return string.format("%q", value)
end

local function target_monitor(name)
  if name then
    return hl.get_monitor(name)
  end
  return hl.get_active_monitor()
end

function M.focus(slot, monitor_name)
  return action(function()
    local monitor = target_monitor(monitor_name)
    if not monitor then
      return
    end
    if not monitor.focused then
      hl.dispatch(hl.dsp.focus({ monitor = monitor.name }))
    end
    local id = M.workspace_id(monitor, slot)
    local workspace = hl.get_workspace(id)
    if workspace and workspace.monitor and workspace.monitor.name ~= monitor.name then
      hl.dispatch(hl.dsp.workspace.move({ workspace = tostring(id), monitor = monitor.name }))
    end
    hl.dispatch(hl.dsp.focus({ workspace = tostring(id) }))
  end, "o.workspaces.focus(" .. slot .. (monitor_name and ", " .. literal(monitor_name) or "") .. ")")
end

function M.move_window(slot, follow)
  return action(function()
    local window = hl.get_active_window()
    local monitor = hl.get_active_monitor()
    if not window or not monitor then
      return
    end
    local id = M.workspace_id(monitor, slot)
    local workspace = hl.get_workspace(id)
    if workspace and workspace.monitor and workspace.monitor.name ~= monitor.name then
      hl.dispatch(hl.dsp.workspace.move({ workspace = tostring(id), monitor = monitor.name }))
    end
    hl.dispatch(hl.dsp.window.move({
      workspace = tostring(id),
      follow = follow ~= false,
      window = "address:" .. window.address,
    }))
  end, "o.workspaces.move_window(" .. slot .. (follow == false and ", false" or "") .. ")")
end

function M.move_to_monitor(direction)
  return action(function()
    local workspace = hl.get_active_workspace()
    if not regular(workspace) then
      return
    end
    local target = hl.get_monitor(direction)
    if not target then
      return
    end
    local id = workspace.id
    local from = hl.get_active_monitor()
    hl.dispatch(hl.dsp.workspace.move({ monitor = target.name }))

    local moved = hl.get_workspace(id)
    if not moved or not moved.monitor or (from and moved.monitor.name == from.name) then
      return
    end

    local blocks = blocks_for(active_monitors())
    local block = blocks[moved.monitor.name]
    local final_id = id
    if block and block_of_id(id) ~= block then
      final_id = adopt(moved, block) or id
    end
    settle(from, blocks)
    hl.dispatch(hl.dsp.focus({ workspace = tostring(final_id) }))
  end, "o.workspaces.move_to_monitor(" .. literal(direction) .. ")")
end

function M.move_window_to_monitor(direction)
  return action(function()
    local target = hl.get_monitor(direction)
    if target then
      hl.dispatch(hl.dsp.window.move({ monitor = target.name }))
    end
  end, "o.workspaces.move_window_to_monitor(" .. literal(direction) .. ")")
end

function M.reconcile(added, gone)
  local monitors = active_monitors(gone)
  if #monitors == 0 then
    return
  end

  local blocks = blocks_for(monitors)
  write_state(monitors, blocks)

  local focused_window = hl.get_active_window()
  local focused_monitor = hl.get_active_monitor()
  local focused_name = focused_monitor and focused_monitor.name
  local changed = false

  -- Move every workspace on an active monitor into that monitor's block. This
  -- renumbers guests into the new block when a display takes over 1-10, and
  -- shifts an external's workspaces to 11-20 when the laptop joins it.
  local attempts = 0
  while attempts < 100 do
    attempts = attempts + 1
    local progress = false
    local workspaces = hl.get_workspaces()
    table.sort(workspaces, function(left, right)
      return (left.id or 0) < (right.id or 0)
    end)

    for _, workspace in ipairs(workspaces) do
      if regular(workspace) and workspace.monitor and blocks[workspace.monitor.name] then
        local block = blocks[workspace.monitor.name]
        if block_of_id(workspace.id) ~= block then
          if adopt(workspace, block) then
            progress = true
            changed = true
          end
        end
      end
    end
    if not progress then
      break
    end
  end

  -- Each active display shows one of its own workspaces.
  for _, monitor in ipairs(monitors) do
    local block = blocks[monitor.name]
    local current = hl.get_monitor(monitor.name)
    if current then
      local active = current.active_workspace
      if not (regular(active) and block_of_id(active.id) == block) then
        show(current, home_of(current, block))
        changed = true
      end
    end
  end

  if changed then
    if focused_window and hl.get_window("address:" .. focused_window.address) then
      hl.dispatch(hl.dsp.focus({ window = "address:" .. focused_window.address }))
    elseif focused_name and focused_name ~= gone and hl.get_monitor(focused_name) then
      hl.dispatch(hl.dsp.focus({ monitor = focused_name }))
    end
  end
end

return M
