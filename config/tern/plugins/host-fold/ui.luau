-- host-fold, client UI bundle: the "Hosts" panel at the foot of the sidebar.
-- Each row toggles one host group in the native vertical tab list above.

local previous: { [string]: boolean } = {}
local host_of: { [string]: string } = {}

local function update(ui, model)
	local seen: { [string]: boolean } = {}
	for _, host in model.hosts do
		local key = host.key
		host_of[key] = host.name
		seen[key] = true
		if not previous[key] then
			ui.el(key, "panel", "button")
			ui.bind(key, "click")
			ui.el(key .. "chev", key, "span")
			ui.classes(key .. "chev", "hf-chev")
			ui.el(key .. "name", key, "span")
			ui.classes(key .. "name", "hf-name")
			ui.el(key .. "count", key, "span")
			ui.classes(key .. "count", "hf-count")
			previous[key] = true
		end
		local classes = "hf-row"
		if host.collapsed then
			classes = classes .. " collapsed"
		end
		if host.current then
			classes = classes .. " current"
		end
		ui.classes(key, classes)
		ui.text(key .. "chev", if host.collapsed then "▸" else "▾")
		ui.text(key .. "name", host.name)
		ui.text(key .. "count", tostring(host.sessions))
		ui.attr(key, "data-host", host.name)
		ui.attr(key, "aria-expanded", if host.collapsed then "false" else "true")
		local action = if host.collapsed then "Expand " else "Collapse "
		ui.attr(key, "aria-label", action .. host.name .. " host group")
		ui.attr(key, "title", action .. host.name)
	end
	for key in pairs(previous) do
		if not seen[key] then
			ui.remove(key)
			previous[key] = nil
			host_of[key] = nil
		end
	end
end

return {
	mount = function(ui, model)
		ui.el("panel", "", "div")
		ui.classes("panel", "hf-panel")
		ui.el("title", "panel", "div")
		ui.classes("title", "hf-title")
		ui.text("title", "Hosts")
		update(ui, model)
	end,
	update = update,
	event = function(ui, ev)
		if ev.ev == "click" then
			local name = host_of[ev.key]
			if name then
				ui.send(ev.key, "toggle", name)
			end
		end
	end,
}
