-- Hyprland 0.55+: minimalist, Awesome-inspired keyboard workflow.
local lg = "desc:LG Electronics LG ULTRAWIDE"
local aoc = "desc:AOC 2269WM"

hl.monitor({ output = "", mode = "preferred", position = "auto", scale = 1 })
-- 10-bit output: the LG supports it, and Chromium/Brave warns about 8-bit in fullscreen.
hl.monitor({ output = lg, mode = "3440x1440@159.96", position = "0x0", scale = 1, bitdepth = 10 })
-- Top-aligned portrait display to the left. Use transform=3 for the opposite rotation.
hl.monitor({ output = aoc, mode = "1920x1080@60", position = "-1080x0", scale = 1, transform = 1 })

-- Super+T (see the bind below) centers a pane on its LG workspace. Per workspace it keeps
-- the centered window, a snapshot of the tiling it replaced and the placeholders holding
-- the spots of windows brought over from the AOC. Saved to a file to survive reloads.
local center_file = os.getenv("HOME") .. "/.cache/hypr-center.lua"
local centered = {} -- workspace name -> { main = addr, width = fraction, boxes = { {addr,x,y,w,h} }, holds = { [addr] = addr } }
local save_centered -- defined with the Super+T code below
do
    local ok, saved = pcall(dofile, center_file)
    if ok and type(saved) == "table" then centered = saved end
end
local function has_tag(w, tag)
    for _, t in ipairs(w and w.tags or {}) do
        if t:gsub("%*$", "") == tag then return true end
    end
    return false
end

-- "center" layout: the centered window in the middle (half the width unless resized
-- with Super+Alt+H/L), the other panes stacked in the side columns.
local function state_of(ctx)
    for _, t in ipairs(ctx.targets) do
        local w = t.window
        if w and w.workspace then return centered[w.workspace.name] end
    end
end
hl.layout.register("center", {
    recalculate = function(ctx)
        local a, s, main, rest = ctx.area, state_of(ctx), nil, {}
        for _, t in ipairs(ctx.targets) do
            if not main and s and t.window and s.main == t.window.address then
                main = t
            else
                rest[#rest + 1] = t
            end
        end
        main = main or table.remove(rest, 1)
        if not main then return end
        local q = math.floor(a.w * (1 - (s and s.width or 0.5)) / 2)
        main:place({ x = a.x + q, y = a.y, w = a.w - 2 * q, h = a.h })
        local left = math.ceil(#rest / 2)
        for i, t in ipairs(rest) do
            local x, n, j = a.x, left, i
            if i > left then x, n, j = a.x + a.w - q, #rest - left, i - left end
            local h = math.floor(a.h / n)
            t:place({ x = x, y = a.y + (j - 1) * h, w = q, h = j == n and a.h - (n - 1) * h or h })
        end
    end,
    -- "width <px>": grow (or shrink, if negative) the centered window by px on each side.
    layout_msg = function(ctx, msg)
        local s, px = state_of(ctx), tonumber(msg:match("^width (%-?%d+)$"))
        if not s or not px then return false end
        s.width = math.max(0.25, math.min(0.9, (s.width or 0.5) + 2 * px / ctx.area.w))
        save_centered()
        return true
    end,
})

for i = 1, 10 do
    hl.workspace_rule({ workspace = tostring(i), monitor = i <= 5 and lg or aoc,
        default = i == 1 or i == 6, persistent = true,
        layout = centered[tostring(i)] and "lua:center" or nil })
end

hl.env("XCURSOR_SIZE", "20")
hl.env("HYPRCURSOR_SIZE", "20")
hl.env("TERMINAL", "kitty")
hl.config({
    general = {
        layout = "dwindle", gaps_in = 0, gaps_out = 0, border_size = 1,
        resize_on_border = true,
        col = { active_border = "rgba(f7768eff)", inactive_border = "rgba(34363bff)" },
    },
    decoration = { rounding = 0, blur = { enabled = false }, shadow = { enabled = false } },
    animations = { enabled = false },
    dwindle = { preserve_split = true, smart_resizing = true, force_split = 2 },
    input = { kb_layout = "us", kb_variant = "altgr-intl", repeat_delay = 250, repeat_rate = 65,
        follow_mouse = 1, touchpad = { natural_scroll = true }, scroll_factor = 2.0 },
    cursor = { default_monitor = lg },
    misc = { disable_hyprland_logo = true, disable_splash_rendering = true },
    -- Don't switch the monitor to HDR when a fullscreen app asks (Brave does): the switch
    -- blanks the LG for about a second.
    render = { cm_auto_hdr = 0 },
})

local function bind(key, action, repeat_key)
    hl.bind(key, action, { repeating = repeat_key or false })
end
local function exec(key, command)
    bind(key, hl.dsp.exec_cmd(command))
end

for _, motion in ipairs({
    { "H", "left", -40, 0 }, { "J", "down", 0, 40 },
    { "K", "up", 0, -40 }, { "L", "right", 40, 0 },
}) do
    local key, direction, dx, dy = table.unpack(motion)
    bind("SUPER + " .. key, hl.dsp.focus({ direction = direction }), true)
    bind("SUPER + SHIFT + " .. key, function()
        local w = hl.get_active_window()
        if w and w.floating then
            hl.dispatch(hl.dsp.window.move({ x = dx, y = dy, relative = true }))
        else
            hl.dispatch(hl.dsp.window.move({ direction = direction }))
        end
    end, true)
    -- Resize the tile and redistribute space to its neighbours. On a pane centered with
    -- Super+T, H/L shrink/grow it evenly on both sides instead.
    local function resize()
        local w = hl.get_active_window()
        local s = w and w.workspace and centered[w.workspace.name]
        if dx ~= 0 and s and s.main == w.address then
            hl.dispatch(hl.dsp.layout("width " .. dx))
        else
            hl.dispatch(hl.dsp.window.resize({ x = dx, y = dy, relative = true }))
        end
    end
    bind("SUPER + ALT + " .. key, resize, true)
    bind("SUPER + CTRL + ALT + " .. key, resize, true)
end

exec("SUPER + Return", "~/.config/hypr/scripts/open-terminal.sh")
exec("SUPER + R", "rofi -show drun -theme ~/.config/hypr/rofi.rasi")
exec("SUPER + P", "rofi -show powermenu -modi powermenu:~/.config/rofi/scripts/power.sh -theme ~/.config/hypr/rofi.rasi")
exec("SUPER + C", "rofi -show calc -modi calc -no-show-match -no-sort -theme ~/.config/hypr/rofi.rasi -calc-command \"echo -n '{result}' | wl-copy\"")
exec("CTRL + SHIFT + P", "sh -c 'cliphist list | rofi -dmenu -theme ~/.config/hypr/rofi.rasi -theme-str \"window { width: 900px; }\" -theme-str \"listview { lines: 12; }\" -p  | cliphist decode | wl-copy'")
exec("SUPER + B", "pkill -USR1 -x waybar")
bind("SUPER + Q", hl.dsp.window.close())
-- Chromium-based browsers take compositor fullscreen as F11 and hide their tabs and
-- address bar, so fill the screen without telling them; their own F11 still works.
local function is_chromium(w)
    for _, pattern in ipairs({ "^brave", "^chromium", "^google%-chrome", "^vivaldi", "^microsoft%-edge" }) do
        if w.class:match(pattern) then return true end
    end
    return false
end
local function toggle_fullscreen()
    local w = hl.get_active_window()
    if w and is_chromium(w) and w.fullscreen_client == 0 then
        hl.dispatch(hl.dsp.window.fullscreen_state({ internal = w.fullscreen == 2 and 0 or 2, client = 0, action = "set" }))
    else
        hl.dispatch(hl.dsp.window.fullscreen({ mode = "fullscreen", action = "toggle" }))
    end
end
bind("SUPER + F", toggle_fullscreen)
bind("SUPER + M", hl.dsp.window.fullscreen({ mode = "maximized", action = "toggle" }))
bind("SUPER + CTRL + Space", hl.dsp.window.float({ action = "toggle" }))
bind("SUPER + SHIFT + C", hl.dsp.window.center())
bind("SUPER + Space", hl.dsp.layout("togglesplit"))
bind("SUPER + Tab", hl.dsp.focus({ last = true }))
bind("SUPER + U", hl.dsp.focus({ urgent_or_last = true }))
bind("SUPER + Left", hl.dsp.focus({ workspace = "m-1" }))
bind("SUPER + Right", hl.dsp.focus({ workspace = "m+1" }))
bind("SUPER + Escape", hl.dsp.focus({ workspace = "previous" }))
bind("SUPER + CTRL + H", hl.dsp.focus({ monitor = "left" }))
bind("SUPER + CTRL + L", hl.dsp.focus({ monitor = "right" }))
bind("SUPER + CTRL + J", hl.dsp.focus({ monitor = "+1" }))
bind("SUPER + CTRL + K", hl.dsp.focus({ monitor = "-1" }))
bind("SUPER + O", hl.dsp.window.move({ monitor = "+1", follow = true }))

-- Super+T: center the focused pane on its LG workspace (from the AOC: on the LG's current
-- workspace), the other panes moving to the sides, terminals filling empty sides.
-- Super+T again on it (or on a pane brought over from the AOC, or on the placeholder
-- left in its spot there) puts everything back exactly as it was. Super+T on a side
-- pane makes it the centered one.
local stash = "special:centerstash"
local placeholder = [[kitty --title "centered on the LG" sh -c 'printf "\n  Centered on the LG.\n  Super+T brings it back here.\n"; exec sleep infinity']]
local pending -- window from the AOC waiting for its placeholder to open
local rebuilding -- mutes the terminal cwd tracker while the rebuild shuffles focus
local function sel(addr) return "address:" .. addr end
local function win(addr) return addr and hl.get_window(sel(addr)) end
local function wsid(ws) return tonumber(ws) or ws end
local function close(addr) hl.dispatch(hl.dsp.window.close({ window = sel(addr) })) end
local function focus(addr) hl.dispatch(hl.dsp.focus({ window = sel(addr) })) end
local function swap(a, b) hl.dispatch(hl.dsp.window.swap({ window = sel(a), target = sel(b) })) end
local function move(addr, ws) hl.dispatch(hl.dsp.window.move({ workspace = wsid(ws), follow = false, window = sel(addr) })) end
-- A terminal is busy when its shell has a child; read from /proc, as forking pgrep
-- from here would stall the compositor.
local function children(pid)
    local f = io.open("/proc/" .. pid .. "/task/" .. pid .. "/children")
    local list = f and f:read("a") or ""
    if f then f:close() end
    return list:gmatch("%d+")
end
local function busy(pid)
    for c in children(pid) do
        if children(c)() then return true end
    end
    return false
end
local function tiled(ws)
    local out = {}
    for _, w in ipairs(hl.get_workspace_windows(wsid(ws))) do
        if not w.floating then out[#out + 1] = w end
    end
    return out
end
local function dump(v)
    if type(v) ~= "table" then return string.format("%q", v) end
    local out = {}
    for k, x in pairs(v) do out[#out + 1] = "[" .. dump(k) .. "]=" .. dump(x) end
    return "{" .. table.concat(out, ",") .. "}"
end
function save_centered()
    local f = io.open(center_file, "w")
    if f then
        f:write("return " .. dump(centered))
        f:close()
    end
end
local function snapshot(ws)
    local bs, boxes = hl.get_config("general.border_size") or 0, {}
    for _, w in ipairs(tiled(ws)) do
        boxes[#boxes + 1] = { addr = w.address, x = w.at.x - bs, y = w.at.y - bs,
            w = w.size.x + 2 * bs, h = w.size.y + 2 * bs }
    end
    return boxes
end
-- The dwindle tree behind a snapshot: every dwindle layout splits cleanly in two.
local function cut_tree(boxes)
    if #boxes == 1 then return { leaf = boxes[1].addr } end
    for _, vert in ipairs({ true, false }) do
        local function span(b) if vert then return b.x, b.x + b.w end return b.y, b.y + b.h end
        local lo, hi = math.huge, -math.huge
        for _, b in ipairs(boxes) do
            local s, e = span(b)
            lo, hi = math.min(lo, s), math.max(hi, e)
        end
        for _, c in ipairs(boxes) do
            local _, cut = span(c)
            local A, B = {}, {}
            for _, b in ipairs(boxes) do
                local s, e = span(b)
                if e <= cut + 2 then A[#A + 1] = b elseif s >= cut - 2 then B[#B + 1] = b else A = nil break end
            end
            if A and #A > 0 and #B > 0 then
                local ta, tb = cut_tree(A), cut_tree(B)
                if ta and tb then return { vert = vert, ratio = 2 * (cut - lo) / (hi - lo), a = ta, b = tb } end
            end
        end
    end
end
local function prune(n, alive)
    if not n then return nil end
    if n.leaf then return alive[n.leaf] and n or nil end
    local a, b = prune(n.a, alive), prune(n.b, alive)
    if a and b then return { vert = n.vert, ratio = n.ratio, a = a, b = b } end
    return a or b
end
local function first_leaf(n)
    while not n.leaf do n = n.a end
    return n.leaf
end
-- Re-insert the stashed windows split by split: dwindle splits the focused window, then
-- orientation, side and ratio are corrected to match the snapshot.
local function build(ws, n)
    if n.leaf then return end
    local a, b = first_leaf(n.a), first_leaf(n.b)
    focus(a)
    move(b, ws)
    focus(b)
    local wa, wb = win(a), win(b)
    if (math.abs(wa.at.y - wb.at.y) <= 2) ~= n.vert then
        hl.dispatch(hl.dsp.layout("togglesplit"))
        wa, wb = win(a), win(b)
    end
    if not (n.vert and wb.at.x > wa.at.x or not n.vert and wb.at.y > wa.at.y) then
        hl.dispatch(hl.dsp.layout("swapsplit"))
    end
    hl.dispatch(hl.dsp.layout(string.format("splitratio %.4f exact", n.ratio)))
    build(ws, n.a)
    build(ws, n.b)
end
local function fill(ws, main)
    local others = 0
    for _, w in ipairs(tiled(ws)) do
        if w.address ~= main then others = others + 1 end
    end
    for _ = others + 1, 2 do
        hl.exec_cmd("~/.config/hypr/scripts/open-terminal.sh",
            { workspace = ws .. " silent", tag = "+centerfill", no_initial_focus = true })
    end
end
local function uncenter(ws)
    local s = centered[ws]
    centered[ws] = nil
    save_centered()
    local known, back = {}, s.main
    for _, b in ipairs(s.boxes) do known[b.addr] = true end
    -- Windows from the AOC swap back into their spots; their placeholders go away.
    for visitor, hold in pairs(s.holds) do
        if win(visitor) and win(hold) then swap(visitor, hold) end
        if win(hold) then close(hold) end
    end
    -- Stash every pane, switch back to dwindle, and rebuild the old tree on the next tick.
    local alive, extras, holds = {}, {}, {}
    for _, h in pairs(s.holds) do holds[h] = true end
    for _, w in ipairs(tiled(ws)) do
        move(w.address, stash)
        if known[w.address] then
            alive[w.address] = true
        elseif has_tag(w, "centerfill") and not busy(w.pid) then
            close(w.address)
        elseif not holds[w.address] then
            extras[#extras + 1] = w.address
        end
    end
    hl.workspace_rule({ workspace = ws, layout = "dwindle" })
    local tree = prune(cut_tree(s.boxes), alive)
    hl.timer(function()
        rebuilding = true
        local last
        if tree then
            last = first_leaf(tree)
            move(last, ws)
            build(ws, tree)
        end
        for _, e in ipairs(extras) do
            if last then focus(last) end
            move(e, ws)
            last = last or e
        end
        rebuilding = false
        if win(back) then focus(back) end
    end, { timeout = 1, type = "oneshot" })
end
hl.on("window.open", function(hold)
    if not has_tag(hold, "centerhold") then return end
    local p = pending
    pending = nil
    if not p or not win(p.visitor) then return close(hold.address) end
    local s = centered[p.ws] or { boxes = p.boxes, holds = {} }
    centered[p.ws] = s
    s.main = p.visitor
    s.holds[p.visitor] = hold.address
    save_centered()
    swap(p.visitor, hold.address)
    hl.workspace_rule({ workspace = p.ws, layout = "lua:center" })
    focus(p.visitor)
    fill(p.ws, p.visitor)
end)
local function toggle_center()
    local w, mon = hl.get_active_window(), hl.get_monitor(lg)
    if not w or w.floating or w.fullscreen ~= 0 or not w.workspace or not mon or pending then return end
    for ws, s in pairs(centered) do
        for visitor, hold in pairs(s.holds) do
            if w.address == hold or w.address == visitor then return uncenter(ws) end
        end
    end
    local ws = w.workspace.name
    local s = centered[ws]
    if s and s.main == w.address then return uncenter(ws) end
    if s then -- a side pane trades places with the centered one
        local old = s.main
        s.main = w.address
        save_centered()
        if win(old) then swap(old, w.address) end
        focus(w.address)
        return
    end
    if not w.monitor or w.monitor.name ~= mon.name then
        -- From the AOC: a placeholder keeps its spot there (swapped in once it opens).
        local target = mon.active_workspace and mon.active_workspace.name
        if not target or target:match("^special") then return end
        pending = { visitor = w.address, ws = target, boxes = centered[target] and nil or snapshot(target) }
        hl.exec_cmd(placeholder, { workspace = target .. " silent", tag = "+centerhold", no_initial_focus = true })
        return
    end
    centered[ws] = { main = w.address, boxes = snapshot(ws), holds = {} }
    save_centered()
    hl.workspace_rule({ workspace = ws, layout = "lua:center" })
    fill(ws, w.address)
end
bind("SUPER + T", toggle_center)
exec("SUPER + CTRL + R", "hyprctl reload")
exec("SUPER + SHIFT + M", "hyprctl reload")
exec("CTRL + Space", "makoctl dismiss --all")
exec("SUPER + N", "makoctl restore")
exec("SUPER + G", "~/.local/share/quickshell-lockscreen/lock.sh")
exec("SUPER + SHIFT + S", "~/.config/hypr/scripts/screenshot.sh")
exec("SUPER + SHIFT + R", "~/.config/hypr/scripts/screenrecord.sh")

for i = 1, 10 do
    bind("SUPER + " .. (i % 10), hl.dsp.focus({ workspace = i }))
    bind("SUPER + SHIFT + " .. (i % 10), hl.dsp.window.move({ workspace = i, follow = false }))
end
hl.bind("SUPER + mouse:272", hl.dsp.window.drag(), { mouse = true })
hl.bind("SUPER + mouse:273", hl.dsp.window.resize(), { mouse = true })
for _, volume in ipairs({ { "XF86AudioRaiseVolume", "1%+" }, { "XF86AudioLowerVolume", "1%-" },
    { "ALT + Up", "1%+" }, { "ALT + Down", "1%-" } }) do
    bind(volume[1], hl.dsp.exec_cmd("wpctl set-volume -l 1 @DEFAULT_AUDIO_SINK@ " .. volume[2]), true)
end
exec("XF86AudioMute", "wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle")
exec("ALT + M", "wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle")
bind("XF86MonBrightnessUp", hl.dsp.exec_cmd("brightnessctl -d amdgpu_bl1 set 10%+"), true)
bind("XF86MonBrightnessDown", hl.dsp.exec_cmd("brightnessctl -d amdgpu_bl1 set 10%-"), true)

hl.window_rule({ name = "picture-in-picture", match = { title = "^(Picture-in-Picture|Picture in picture)$" },
    float = true, size = "30% 30%", pin = true })
-- Chromium's "... is sharing your screen" bar: its Hide button doesn't work on
-- Wayland, so park it on a hidden special workspace. Stop sharing from the app.
hl.window_rule({ name = "share-indicator", match = { title = ".*is sharing (your screen|a window|this tab)\\.?$" },
    workspace = "special:share-indicator silent", no_initial_focus = true })
-- Remember the last focused terminal's directory for Super+Return.
hl.on("window.active", function()
    if rebuilding then return end
    hl.exec_cmd("sh ~/.config/hypr/scripts/track-terminal-cwd.sh")
end)
hl.on("hyprland.start", function()
    hl.exec_cmd("dbus-update-activation-environment --systemd WAYLAND_DISPLAY XDG_CURRENT_DESKTOP")
    hl.exec_cmd("pgrep -x mako >/dev/null || mako")
    hl.exec_cmd("pgrep -x hyprpaper >/dev/null || hyprpaper")
    hl.exec_cmd("pgrep -xf 'wl-paste --type text --watch cliphist store' >/dev/null || wl-paste --type text --watch cliphist store")
    hl.exec_cmd("pgrep -xf 'wl-paste --type image --watch cliphist store' >/dev/null || wl-paste --type image --watch cliphist store")
    hl.exec_cmd("sh ~/.config/hypr/scripts/start-bar.sh")
    if hl.get_monitor(lg) then
        hl.dispatch(hl.dsp.focus({ workspace = 1 }))
    end
end)
