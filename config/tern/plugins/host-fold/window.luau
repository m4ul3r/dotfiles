--!strict
-- host-fold, window half: folds host groups in Tern's vertical tab list.
-- Host headers have no collapse control of their own, so this plugin:
--   * hides the session groups between a collapsed host's header and the next
--     host header with a generated global CSS sheet,
--   * shows a small "Hosts" panel at the foot of the sidebar with one
--     clickable row per host (and palette commands for the same actions),
--   * keeps the set of collapsed hosts in tern.kv so it survives reloads and
--     is shared by every window on this machine.

local tern = require("tern")

local MOUNT_ID = "panel"
local CSS_NAME = "collapse"
local KV_KEY = "collapsed_hosts"
local POLL_MS = 2000

type HostRow = {
	key: string,
	name: string,
	collapsed: boolean,
	sessions: number,
	current: boolean,
}

local collapsed: { [string]: boolean } = {}
local rows: { HostRow } = {}
local mounted = false
local last_sig = ""
local poll: TimerHandle? = nil
local boot: TimerHandle? = nil

local function read_state(): { [string]: boolean }
	local saved = tern.kv.get(KV_KEY)
	local out: { [string]: boolean } = {}
	if type(saved) == "table" then
		for name, on in pairs(saved) do
			if type(name) == "string" and name ~= "" and on then
				out[name] = true
			end
		end
	end
	return out
end

local function same_state(a: { [string]: boolean }, b: { [string]: boolean }): boolean
	for name in pairs(a) do
		if not b[name] then
			return false
		end
	end
	for name in pairs(b) do
		if not a[name] then
			return false
		end
	end
	return true
end

local function save_state()
	if next(collapsed) == nil then
		tern.kv.set(KV_KEY, nil)
	else
		tern.kv.set(KV_KEY, collapsed)
	end
end

-- CSS string literal content: escape backslash, single quote and newlines.
local function css_escape(s: string): string
	local out = (s:gsub("\\", "\\\\"):gsub("'", "\\'"))
	out = out:gsub("\r", "\\d "):gsub("\n", "\\a ")
	return out
end

-- Tern renders each host header as `div.tn-vt-host > button.tn-vt-host-name`
-- with a title beginning `<name> · <state> · Host details`, followed by its
-- sibling `div.nav-group` session groups until the next host header.
local function apply_css()
	local rules: { string } = {}
	for name in pairs(collapsed) do
		local prefix = css_escape(name) .. " ·"
		local title = "[title^='" .. prefix .. "']"
		local host = "nav.tn-vt > .tn-vt-host:has(> .tn-vt-host-name" .. title .. ")"
		-- Hide the session groups after this host, but not groups after any
		-- later host header.
		table.insert(
			rules,
			host
				.. " ~ .nav-group:not(.tn-vt-host:has(> .tn-vt-host-name"
				.. title
				.. ") ~ .tn-vt-host ~ .nav-group) { display: none !important; }"
		)
		-- Mark the collapsed host header; clicking it still opens Host
		-- details, so say "collapsed" rather than draw an unclickable chevron.
		table.insert(
			rules,
			host
				.. " > .tn-vt-host-name::after { content: 'collapsed'; margin-left: -2px; font: 500 10px/1 var(--sans); color: var(--t4); flex: none; }"
		)
		table.insert(
			rules,
			host .. " > .tn-vt-host-name .nm { color: var(--t3); }"
		)
	end
	tern.css(CSS_NAME, table.concat(rules, "\n"))
end

local refresh_ui: (WindowCx) -> ()
local apply_all: (WindowCx, boolean) -> ()

local function build_model(): any
	local hosts = {}
	for _, row in ipairs(rows) do
		table.insert(hosts, {
			key = row.key,
			name = row.name,
			collapsed = row.collapsed,
			sessions = row.sessions,
			current = row.current,
		})
	end
	return { hosts = hosts }
end

function refresh_ui(cx: WindowCx)
	local list = cx.hosts:list()
	local next_rows: { HostRow } = {}
	local parts: { string } = {}
	for _, host in ipairs(list) do
		local name = tostring(host.name)
		local count = if type(host.sessions) == "table" then #host.sessions else 0
		local row: HostRow = {
			key = "h" .. tostring(host.id),
			name = name,
			collapsed = collapsed[name] == true,
			sessions = count,
			current = host.current == true,
		}
		table.insert(next_rows, row)
		table.insert(parts, table.concat({
			row.key,
			row.name,
			tostring(row.sessions),
			tostring(row.current),
			tostring(row.collapsed),
		}, "|"))
	end
	rows = next_rows
	local sig = table.concat(parts, "\n")
	local model = build_model()
	if not mounted then
		tern.ui.mount(MOUNT_ID, {
			ui = "panel",
			slot = "sidebar.panel",
			model = model,
			event = function(ev, ecx)
				if ev.ev == "toggle" and type(ev.value) == "string" and ev.value ~= "" then
					local name = ev.value
					collapsed[name] = if collapsed[name] then nil else true
					save_state()
					apply_css()
					refresh_ui(ecx)
				elseif ev.ev == "collapse_all" then
					apply_all(ecx, true)
				elseif ev.ev == "expand_all" then
					apply_all(ecx, false)
				end
			end,
			closed = function(_reason, _err, _ecx)
				mounted = false
			end,
		})
		mounted = true
		last_sig = sig
	elseif sig ~= last_sig then
		tern.ui.update(MOUNT_ID, model)
		last_sig = sig
	end
end

function apply_all(cx: WindowCx, value: boolean)
	local changed = false
	if value then
		for _, host in ipairs(cx.hosts:list()) do
			local name = tostring(host.name)
			if not collapsed[name] then
				collapsed[name] = true
				changed = true
			end
		end
	else
		if next(collapsed) ~= nil then
			collapsed = {}
			changed = true
		end
	end
	if changed then
		save_state()
		apply_css()
		refresh_ui(cx)
	end
end

local function sync_from_kv(cx: WindowCx?)
	local saved = read_state()
	if not same_state(saved, collapsed) then
		collapsed = saved
		apply_css()
		if cx then
			refresh_ui(cx)
		end
	end
end

local function toggle_host(name: string, cx: WindowCx)
	if name == "" then
		return
	end
	collapsed[name] = if collapsed[name] then nil else true
	save_state()
	apply_css()
	refresh_ui(cx)
end

local function toggle_picker(cx: WindowCx)
	local items = {}
	for _, host in ipairs(cx.hosts:list()) do
		local name = tostring(host.name)
		local is_collapsed = collapsed[name] == true
		local count = if type(host.sessions) == "table" then #host.sessions else 0
		table.insert(items, {
			label = name,
			detail = (if is_collapsed then "collapsed" else "expanded")
				.. " · "
				.. tostring(count)
				.. (if count == 1 then " session" else " sessions"),
			icon = if is_collapsed then "chev-r" else "chev-up",
			name = name,
		})
	end
	if #items == 0 then
		return
	end
	cx:pick({ items = items, placeholder = "Collapse or expand host", icon = "sidebar" }):next(
		function(item, err, next_cx)
			if err or item == nil then
				return
			end
			if type(item.name) == "string" then
				toggle_host(item.name, next_cx)
			end
		end
	)
end

tern.command({
	id = "toggle",
	title = "Collapse or expand a host…",
	icon = "sidebar",
	group = "Host Fold",
	run = toggle_picker,
})

tern.command({
	id = "toggle_current",
	title = "Collapse or expand the current host",
	icon = "sidebar",
	group = "Host Fold",
	run = function(cx)
		local host = cx.hosts:current()
		if host then
			toggle_host(tostring(host.name), cx)
		end
	end,
})

tern.command({
	id = "collapse_all",
	title = "Collapse all hosts",
	icon = "chev-r",
	group = "Host Fold",
	run = function(cx)
		apply_all(cx, true)
	end,
})

tern.command({
	id = "expand_all",
	title = "Expand all hosts",
	icon = "chev-up",
	group = "Host Fold",
	run = function(cx)
		apply_all(cx, false)
	end,
})

local function poll_fire(cx: WindowCx?)
	if cx then
		sync_from_kv(cx)
		refresh_ui(cx)
	end
	poll = tern.timer(POLL_MS, poll_fire)
end

tern.on("window_start", function(cx: WindowCx)
	sync_from_kv(cx)
	refresh_ui(cx)
end)

tern.on("unload", function(_cx: WindowCx)
	if boot then
		boot:cancel()
		boot = nil
	end
	if poll then
		poll:cancel()
		poll = nil
	end
end)

-- Read persisted state and apply CSS immediately at load, without waiting for
-- a window context (a reload does not fire window_start again).
collapsed = read_state()
apply_css()

-- A reload needs the boot timer to mount the sidebar panel again; window_start
-- does not fire again for a plugin that already ran in this window.
boot = tern.timer(50, function(cx: WindowCx?)
	boot = nil
	if cx then
		refresh_ui(cx)
	end
	if poll == nil then
		poll = tern.timer(POLL_MS, poll_fire)
	end
end)
