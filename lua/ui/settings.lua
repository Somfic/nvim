-- UI settings: where they're remembered, the simple ones (borders, line numbers),
-- and a menu over all of them (<leader>u. or :UI).
--
-- Preferences are kept in ui.json in this repo (next to init.lua), so they're
-- synced with the config: read on startup, rewritten whenever one changes, one
-- setting per line so diffs are readable. Caches Neovim can rebuild (which themes
-- are dark or light) stay out of the repo, in ~/.local/state/nvim/ui-cache.json.
local M = {}

local state = vim.fn.stdpath("state")
local stores = {
    prefs = { file = vim.fn.stdpath("config") .. "/ui.json" },
    cache = { file = state .. "/ui-cache.json" },
}
local cache_keys = { theme_modes = true }

local function read_json(path)
    local f = io.open(path, "r")
    if not f then return nil end
    local ok, decoded = pcall(vim.json.decode, f:read("*a"))
    f:close()
    return ok and type(decoded) == "table" and decoded or nil
end

-- Pretty enough to diff: sorted keys, one per line (values are flat, or the cache)
local function encode(data)
    local keys = vim.tbl_keys(data)
    table.sort(keys)
    local lines = {}
    for i, key in ipairs(keys) do
        lines[i] = ("  %s: %s%s"):format(vim.json.encode(key), vim.json.encode(data[key]), i < #keys and "," or "")
    end
    return "{\n" .. table.concat(lines, "\n") .. "\n}\n"
end

local function write(store)
    local f = io.open(store.file, "w")
    if f then
        f:write(encode(store.data))
        f:close()
    end
end

local function load(store)
    if store.data then return store.data end
    store.data = read_json(store.file)
    if not store.data then
        -- before this, everything was in ~/.local/state/nvim/ui.json: take this
        -- store's part of it
        store.data = {}
        local old = read_json(state .. "/ui.json")
        if old then
            for key, value in pairs(old) do
                if (cache_keys[key] ~= nil) == (store == stores.cache) then store.data[key] = value end
            end
            if next(store.data) then write(store) end
        end
    end
    return store.data
end

local function store_of(key)
    return cache_keys[key] and stores.cache or stores.prefs
end

-- Settings that used to have a file of their own; read once if ui.json lacks them.
local legacy = {
    colorscheme = "colorscheme",
    transparent = "transparent",
    statusline = "statusline",
    gutter = "right_gutter",
}

function M.get(key, default)
    local d = load(store_of(key))
    if d[key] == nil and legacy[key] then
        local f = io.open(state .. "/" .. legacy[key], "r")
        if f then
            local value = vim.trim(f:read("*a"))
            f:close()
            if key == "gutter" and value == "scrollbar" then value = "compact" end -- old name
            if value ~= "" then d[key] = value end
        end
    end
    if d[key] == nil then return default end
    return d[key]
end

function M.set(key, value)
    local store = store_of(key)
    local d = load(store)
    if type(value) ~= "table" and d[key] == value then return end
    d[key] = value
    write(store)
end

-- Plugins can only be loaded once lazy has read all the specs, so settings that
-- load one wait for this.
local started = false
vim.api.nvim_create_autocmd("User", {
    pattern = "LazyDone",
    once = true,
    callback = function() started = true end,
})

-- A setting with a fixed set of choices: applied on startup, picked (with live
-- preview) from its own key and from the menu.
local function option(def)
    local apply = def.apply
    apply(M.get(def.key, def.default))
    -- This module is first loaded while plugin specs are read, before any plugin
    -- is: apply again once the startup plugins are in (snacks), and once the
    -- lazy-loaded ones are (which-key, noice).
    for _, event in ipairs({ "LazyDone", "VeryLazy" }) do
        vim.api.nvim_create_autocmd("User", {
            pattern = event,
            once = true,
            callback = function() apply(M.get(def.key, def.default)) end,
        })
    end
    local function pick()
        local before = M.get(def.key, def.default)
        require("ui.select")({
            title = def.name,
            items = vim.deepcopy(def.choices),
            current = before,
            preview = function(item) apply(item.text) end,
            confirm = function(item) M.set(def.key, item.text) end,
            cancel = function() apply(before) end,
        })
    end
    vim.keymap.set("n", def.map, pick, { desc = def.name })
end

-- Borders of floating windows: LSP hover/signature/diagnostics and snacks windows
-- follow 'winborder'; which-key and noice's command line are told directly.
option({
    key = "border",
    name = "Borders",
    map = "<leader>uB",
    default = "rounded",
    choices = {
        { text = "rounded", desc = "╭─╮" },
        { text = "single", desc = "┌─┐" },
        { text = "bold", desc = "┏━┓" },
        { text = "double", desc = "╔═╗" },
        { text = "solid", desc = "padding, no line" },
        { text = "none", desc = "no border" },
    },
    apply = function(border)
        vim.o.winborder = border
        -- only once loaded: touching their config earlier would set them up early
        if package.loaded["which-key"] then
            pcall(function() require("which-key.config").win.border = border end)
        end
        if package.loaded["noice"] then
            -- noice keeps only the views you override, merged over its defaults
            local opts = require("noice.config").options
            opts.views = opts.views or {}
            opts.views.cmdline_popup = vim.tbl_deep_extend("force", opts.views.cmdline_popup or {}, {
                border = { style = border == "bold" and "single" or border }, -- nui has no "bold"
            })
        end
    end,
})

option({
    key = "numbers",
    name = "Line numbers",
    map = "<leader>un",
    default = "none",
    choices = {
        { text = "none", desc = "position is in the statusline" },
        { text = "absolute", desc = "1 2 3" },
        { text = "relative", desc = "distance from the cursor" },
        { text = "hybrid", desc = "relative, current line absolute" },
        { text = "current", desc = "only the current line's number" },
    },
    apply = function(mode)
        local number = mode ~= "none" and mode ~= "relative"
        local relative = mode == "relative" or mode == "hybrid"
        -- "current": the number column, drawn by hand with only the cursor line's
        -- number (folds, signs, number: what the default column shows)
        local column = mode == "current" and "%C%s%=%{v:relnum == 0 && v:virtnum == 0 ? v:lnum : ''} " or ""
        vim.go.number, vim.go.relativenumber, vim.go.statuscolumn = number, relative, column
        -- open windows too, but only ones showing files (not pickers, trees, ...)
        for _, win in ipairs(vim.api.nvim_list_wins()) do
            if vim.bo[vim.api.nvim_win_get_buf(win)].buftype == "" then
                vim.wo[win].number, vim.wo[win].relativenumber = number, relative
                vim.wo[win].statuscolumn = column
            end
        end
    end,
})

-- A line's number as the Line numbers setting would show it, for lists of lines
-- (the f / r pickers): `cursor` is the line the cursor was on. nil: no number
-- column at all; "": this line's number is blank.
function M.line_number(lnum, cursor)
    local mode = M.get("numbers", "none")
    if mode == "none" then return nil end
    if mode == "absolute" or lnum == cursor and mode ~= "relative" then return tostring(lnum) end
    if mode == "current" then return "" end
    return tostring(math.abs(lnum - cursor))
end

-- Search look: the layout of the in-file search pickers (f, /, r)
local search_layouts = {
    -- the usual list + preview pane (snacks' line search previews in the code
    -- window instead; put the pane back)
    side = { preset = "default", config = function(layout) layout.preview = nil end },
    top = { preset = "vscode", preview = "main" },
    bottom = { preset = "ivy", preview = "main" },
}
function M.search_layout()
    return vim.deepcopy(search_layouts[M.get("search_look", "bottom")] or search_layouts.bottom)
end

option({
    key = "search_look",
    name = "Search look",
    map = "<leader>u/",
    default = "bottom",
    choices = {
        { text = "bottom", desc = "panel along the bottom, the code window previews" },
        { text = "top", desc = "dropdown at the top, the code window previews" },
        { text = "side", desc = "list left, preview pane right, like other pickers" },
    },
    apply = function() end, -- read when a search opens
})

-- Animations (lua/ui/plugins/cursor.lua, animations.lua; lua/ui/flash.lua).
-- Each plugin is loaded the first time its setting is on.

local function bg(group)
    local v = vim.api.nvim_get_hl(0, { name = group, link = false }).bg
    return v and ("#%06x"):format(v) or nil
end

local smear_ready = false
local function smear(on)
    if not on and not smear_ready then return end
    if not smear_ready then
        require("smear_cursor").setup({
            -- the trail is drawn in the background color; transparent themes have none
            transparent_bg_fallback_color = bg("CursorLine") or "#303030",
        })
        smear_ready = true
    end
    require("smear_cursor").enabled = on
end

option({
    key = "cursor",
    name = "Cursor",
    map = "<leader>uC",
    default = "glide",
    choices = {
        { text = "glide", desc = "slides to where it jumps" },
        { text = "smear", desc = "leaves a short trail, like Neovide" },
        { text = "off", desc = "no animation" },
    },
    apply = function(mode)
        -- mini.animate reads the setting itself when it loads
        if _G.MiniAnimate then MiniAnimate.config.cursor.enable = mode == "glide" end
        if started then smear(mode == "smear") end
    end,
})

option({
    key = "windows",
    name = "Window animations",
    map = "<leader>uw",
    default = "off",
    choices = {
        { text = "on", desc = "splits slide open/closed, resizes animate" },
        { text = "off", desc = "instant" },
    },
    apply = function(value)
        if not _G.MiniAnimate then return end -- reads the setting itself when it loads
        for _, kind in ipairs({ "resize", "open", "close" }) do
            MiniAnimate.config[kind].enable = value == "on"
        end
    end,
})

-- Tabs: how buffers are shown and switched with <Tab>/<S-Tab> (lua/keybindings.lua)
--   classic  the tab bar (bufferline); <Tab> cycles through it
--   picker   no tab bar; <Tab> opens a buffer list (last used first) with a
--            preview, the previous buffer selected (<Tab> again moves on, <CR>
--            switches)
--   none     no tab bar; <Tab> cycles anyway
option({
    key = "tabs",
    name = "Tabs",
    map = "<leader>u<Tab>",
    default = "classic",
    choices = {
        { text = "classic", desc = "tab bar, <Tab> cycles" },
        { text = "picker", desc = "<Tab> opens a buffer list, like alt-tab" },
        { text = "none", desc = "no tab bar, <Tab> cycles" },
    },
    apply = function(mode) vim.o.showtabline = mode == "classic" and 2 or 0 end,
})

local function buffer_picker(direction)
    local alternate = vim.fn.bufnr("#")
    Snacks.picker.buffers({
        -- just icon, name and directory: no buffer number, :ls flags or :line
        -- (the position still places the preview)
        format = function(item, picker)
            local shown = setmetatable({ pos = false }, { __index = item })
            return Snacks.picker.format.filename(shown, picker)
        end,
        on_show = function(picker)
            -- <Tab>: start on the previous buffer, like alt-tab; <S-Tab>: the
            -- least recently used one (the bottom of the list)
            local tries = 0
            local function select()
                local items = picker:items()
                if #items == 0 and tries < 10 then
                    tries = tries + 1
                    return vim.defer_fn(select, 10)
                end
                local target = #items
                if direction > 0 then
                    for i, item in ipairs(items) do
                        if item.buf == alternate then target = i end
                    end
                    if alternate == -1 then target = math.min(2, #items) end
                end
                picker.list:view(target)
            end
            vim.schedule(select)
        end,
    })
end

-- <Tab> (1) / <S-Tab> (-1)
function M.tab(direction)
    local mode = M.get("tabs", "classic")
    if mode == "picker" then return buffer_picker(direction) end
    require("ui.slide").switch(direction, function()
        vim.cmd(direction > 0 and "BufferLineCycleNext" or "BufferLineCyclePrev")
    end)
    if mode == "classic" then M.zen_peek_tabs() end -- show the tabs a moment in zen
end

option({
    key = "slide",
    name = "Tab slide",
    map = "<leader>uT",
    default = "on",
    choices = {
        { text = "on", desc = "<Tab>/<S-Tab> slide the content sideways" },
        { text = "off", desc = "switch instantly" },
    },
    apply = function(value) require("ui.slide").enabled = value == "on" end,
})

option({
    key = "flashes",
    name = "Edit flashes",
    map = "<leader>ue",
    default = "animated",
    choices = {
        { text = "animated", desc = "yank, paste, undo, redo fade out" },
        { text = "simple", desc = "plain highlight" },
        { text = "off", desc = "nothing" },
    },
    apply = function(mode) require("ui.flash").mode = mode end,
})

-- Wrap guide: a faint dotted line at this column (lua/ui/plugins/virt-column.lua)
option({
    key = "guide",
    name = "Wrap guide",
    map = "<leader>ug",
    default = "100",
    choices = {
        { text = "80", desc = "column 80" },
        { text = "100", desc = "column 100" },
        { text = "120", desc = "column 120" },
        { text = "off", desc = "no line" },
    },
    apply = function(column)
        if package.loaded["virt-column"] then
            require("virt-column").update({ virtcolumn = column == "off" and "" or column })
            vim.cmd("redraw!") -- it draws on redraw; windows behind the picker wouldn't
        end
    end,
})

-- Focus: code outside the current scope dimmed, animated as the cursor moves
-- (snacks.dim). Zen turns it on too, and back to this setting when it closes.
option({
    key = "focus",
    name = "Focus",
    map = "<leader>uD",
    default = "off",
    choices = {
        { text = "on", desc = "dim everything but the current scope" },
        { text = "off", desc = "all code at full color" },
    },
    apply = function(value)
        if not Snacks then return end
        if value == "on" and not Snacks.dim.enabled then
            Snacks.dim.enable()
        elseif value == "off" and Snacks.dim.enabled then
            Snacks.dim.disable()
        end
    end,
})

-- Zen: the current buffer alone, centered, at the wrap guide's width plus room for
-- the sign column (snacks.zen), with focus dimming on while it's open.
local function zen()
    local guide = tonumber(M.get("guide", "100")) or 100
    Snacks.zen({
        win = {
            width = guide + 6,
            -- hide the editor behind instead of dimming it: an opaque backdrop in the
            -- theme's background (99%: snacks skips a backdrop at 100); with a
            -- transparent background it's the terminal's
            backdrop = { transparent = false, blend = 99 },
        },
    })
end
vim.keymap.set("n", "<leader>uz", zen, { desc = "Zen (centered)" })

-- In zen the tab bar is hidden (zen's window and backdrop cover the top row, and
-- nothing is drawn above a float). <Tab>/<S-Tab> there call this: the tab bar is
-- shown as a copy, a one-line float over zen's top row, so the code doesn't move.
-- It goes away once no <Tab> has come for a moment.
local peek_timer = assert(vim.uv.new_timer())
local peek_ns = vim.api.nvim_create_namespace("ui_zen_tabs")
local peek_buf, peek_win

local function hide_tabs()
    if peek_win and vim.api.nvim_win_is_valid(peek_win) then vim.api.nvim_win_close(peek_win, true) end
    peek_win = nil
end

local function show_tabs(zindex)
    if vim.o.tabline == "" then return end
    -- the tab bar as it would be drawn: its text, and where each highlight starts
    local tabs = vim.api.nvim_eval_statusline(vim.o.tabline, {
        use_tabline = true,
        highlights = true,
        maxwidth = vim.o.columns,
    })
    if not (peek_buf and vim.api.nvim_buf_is_valid(peek_buf)) then
        peek_buf = vim.api.nvim_create_buf(false, true)
        vim.bo[peek_buf].bufhidden = "hide"
    end
    vim.api.nvim_buf_set_lines(peek_buf, 0, -1, false, { tabs.str })
    vim.api.nvim_buf_clear_namespace(peek_buf, peek_ns, 0, -1)
    for i, h in ipairs(tabs.highlights) do
        local stop = tabs.highlights[i + 1] and tabs.highlights[i + 1].start or #tabs.str
        local group = h.groups and h.groups[#h.groups] or h.group
        if stop > h.start and group then
            vim.api.nvim_buf_set_extmark(peek_buf, peek_ns, 0, h.start, { end_col = stop, hl_group = group })
        end
    end
    local config = {
        relative = "editor",
        row = 0,
        col = 0,
        width = vim.o.columns,
        height = 1,
        style = "minimal",
        border = "none",
        focusable = false,
        zindex = zindex,
    }
    if peek_win and vim.api.nvim_win_is_valid(peek_win) then
        vim.api.nvim_win_set_config(peek_win, config)
    else
        config.noautocmd = true
        peek_win = vim.api.nvim_open_win(peek_buf, false, config)
        vim.wo[peek_win].winhighlight = "Normal:TabLineFill"
    end
end

function M.zen_peek_tabs()
    local z = Snacks.zen.win
    if not (z and z:valid()) then return end
    show_tabs(vim.api.nvim_win_get_config(z.win).zindex + 10)
    peek_timer:stop()
    peek_timer:start(1500, 0, vim.schedule_wrap(hide_tabs))
end

-- :q in zen quits like anywhere else: zen is a float over the real window, so :q
-- alone would only close the float (leave zen). Quit the window beneath it too.
vim.api.nvim_create_autocmd("QuitPre", {
    group = vim.api.nvim_create_augroup("ZenQuit", { clear = true }),
    callback = function()
        local win = Snacks.zen.win
        if win and win:valid() and vim.api.nvim_get_current_win() == win.win then
            vim.schedule(function()
                local ok, err = pcall(vim.cmd.quit)
                if not ok then vim.notify(tostring(err), vim.log.levels.ERROR) end
            end)
        end
    end,
})

-- The menu. Each entry opens that setting's own picker (through its keymap).
local entries = {
    { name = "Theme", map = "<leader>uc", value = function() return vim.g.colors_name end },
    { name = "Transparency", map = "<leader>ut", value = function() return vim.g.transparent and "on" or "off" end },
    { name = "Font", map = "<leader>uf", value = function() return M.get("font", "terminal's own") end },
    { name = "Statusline", map = "<leader>us", value = function() return M.get("statusline", "minimal") end },
    { name = "Right gutter", map = "<leader>um", value = function() return M.get("gutter", "compact") end },
    { name = "Borders", map = "<leader>uB", value = function() return M.get("border", "rounded") end },
    { name = "Line numbers", map = "<leader>un", value = function() return M.get("numbers", "none") end },
    { name = "Wrap guide", map = "<leader>ug", value = function() return M.get("guide", "100") end },
    { name = "Cursor", map = "<leader>uC", value = function() return M.get("cursor", "glide") end },
    { name = "Window animations", map = "<leader>uw", value = function() return M.get("windows", "off") end },
    { name = "Edit flashes", map = "<leader>ue", value = function() return M.get("flashes", "animated") end },
    { name = "Search look", map = "<leader>u/", value = function() return M.get("search_look", "bottom") end },
    { name = "Tabs", map = "<leader>u<Tab>", value = function() return M.get("tabs", "classic") end },
    { name = "Tab slide", map = "<leader>uT", value = function() return M.get("slide", "on") end },
    { name = "Focus", map = "<leader>uD", value = function() return M.get("focus", "off") end },
    {
        name = "Zen (centered)",
        map = "<leader>uz",
        value = function() return Snacks.zen.win and Snacks.zen.win:valid() and "on" or "off" end,
    },
}

function M.open()
    local items = {}
    local width = 0
    for _, e in ipairs(entries) do width = math.max(width, #e.name) end
    for _, e in ipairs(entries) do
        table.insert(items, { text = e.name, entry = e, value = tostring(e.value() or "") })
    end
    Snacks.picker.pick({
        title = "UI",
        items = items,
        preview = "none",
        layout = { preset = "select" },
        format = function(item)
            return {
                { item.text .. string.rep(" ", width - #item.text + 2), "SnacksPickerLabel" },
                { item.value, "Special" },
                { "  " .. item.entry.map:gsub("<leader>", "␣"), "Comment" },
            }
        end,
        confirm = function(picker, item)
            picker:close()
            if not item then return end
            vim.schedule(function()
                local map = vim.fn.maparg(item.entry.map, "n", false, true)
                if map.callback then
                    map.callback()
                else
                    vim.api.nvim_feedkeys(vim.keycode(item.entry.map), "m", false)
                end
            end)
        end,
    })
end

vim.keymap.set("n", "<leader>u.", M.open, { desc = "UI settings" })
vim.api.nvim_create_user_command("UI", M.open, { desc = "UI settings" })

return M
