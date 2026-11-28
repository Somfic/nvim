-- Colorscheme + transparency, both remembered across restarts (lua/ui/settings.lua).
--
-- The theme is the last one picked (<leader>uc / :colorscheme), else config.theme.
-- Picker previews fire ColorScheme too, but cancelling restores the original, so
-- the saved name always ends on the theme that's actually active.
--
-- Transparency (<leader>ut) works on top of any theme, built-ins included: the
-- themes themselves are configured solid, and this clears the background of the
-- editor's base groups after each theme loads.
--
-- Fires `User ThemeApplied` once a theme and its transparency are in place (the
-- kitty padding follows it).
local M = {}

local settings = require("ui.settings")
local current -- name of the active colorscheme

-- older versions stored "0"/"1"
local transparent = settings.get("transparent", true)
vim.g.transparent = transparent ~= false and transparent ~= "0" -- on unless turned off

local transparent_groups = {
    "Normal", "NormalNC", "NormalFloat", "FloatBorder", "FloatTitle",
    "SignColumn", "FoldColumn", "LineNr", "CursorLineNr", "EndOfBuffer",
    "StatusLine", "StatusLineNC", "TabLine", "TabLineFill", "WinBar", "WinBarNC",
    "WinSeparator", "VertSplit", "MsgArea",
    "NeoTreeNormal", "NeoTreeNormalNC", "NeoTreeEndOfBuffer",
    "TroubleNormal", "TroubleNormalNC",
}

local function clear_backgrounds()
    for _, group in ipairs(transparent_groups) do
        local hl = vim.api.nvim_get_hl(0, { name = group, link = false })
        if hl.bg or hl.ctermbg then
            hl.bg, hl.ctermbg = nil, nil
            vim.api.nvim_set_hl(0, group, hl)
        end
    end
end

vim.api.nvim_create_autocmd("ColorScheme", {
    group = vim.api.nvim_create_augroup("ThemeState", { clear = true }),
    callback = function(ev)
        if vim.g.transparent then clear_backgrounds() end
        -- the name as picked (kanagawa-dragon), not g:colors_name (just "kanagawa")
        current = ev.match
        settings.set("colorscheme", ev.match)
        settings.set("background", vim.o.background) -- for themes with both modes
        vim.api.nvim_exec_autocmds("User", { pattern = "ThemeApplied" })
    end,
})

vim.o.background = settings.get("background", "dark")
local name = settings.get("colorscheme")
if not (name and pcall(vim.cmd.colorscheme, name)) then
    pcall(vim.cmd.colorscheme, require("config").theme)
end

vim.keymap.set("n", "<leader>ut", function()
    vim.g.transparent = not vim.g.transparent
    settings.set("transparent", vim.g.transparent)
    -- reload the theme so turning it off brings its own backgrounds back
    vim.cmd.colorscheme(current or vim.g.colors_name)
end, { desc = "Toggle transparent background" })

-- Theme picker (<leader>uc): dark or light first, then a theme from that half,
-- previewed live on the file being edited.

-- Installed themes (not nvim's own): name -> colors file
local function installed()
    local themes = {}
    for _, plugin in pairs(require("lazy.core.config").plugins) do
        for _, file in ipairs(vim.fn.globpath(plugin.dir, "colors/*", false, true)) do
            local ext = file:match("%.(%w+)$")
            if ext == "lua" or ext == "vim" then
                themes[vim.fn.fnamemodify(file, ":t:r")] = { file = file, plugin = plugin.name }
            end
        end
    end
    return themes
end

-- Some two-mode themes remember being loaded light (in a global) and stay light
-- even with 'background' dark: theme name prefix -> config global, its dark style.
local sticky_light = {
    onedark = { var = "onedark_config", dark = "dark" },
    bamboo = { var = "bamboo_config", dark = "vulgaris" },
}

-- Load a theme in the given mode
local function load(name, background)
    vim.o.background = background
    if background == "dark" then
        for prefix, sticky in pairs(sticky_light) do
            local cfg = vim.g[sticky.var]
            if vim.startswith(name, prefix) and cfg and cfg.style == "light" then
                cfg.style = sticky.dark
                vim.g[sticky.var] = cfg
            end
        end
    end
    vim.cmd.colorscheme(name)
end

-- dark/light by the brightness of the background it sets ('background' if none)
local function measure(name, background)
    if not pcall(load, name, background) then return nil end
    local bg = vim.api.nvim_get_hl(0, { name = "Normal", link = false }).bg
    if not bg then return vim.o.background end
    local r, g, b = math.floor(bg / 65536) % 256, math.floor(bg / 256) % 256, bg % 256
    return (0.299 * r + 0.587 * g + 0.114 * b) / 255 < 0.5 and "dark" or "light"
end

-- Each theme as "dark", "light" or "both" (it follows 'background'), found by
-- loading it both ways. Cached in ui.json; only new themes are loaded.
local function classify(themes)
    local modes = settings.get("theme_modes", {})
    local todo, plugins = {}, {}
    for name, theme in pairs(themes) do
        if not modes[name] then
            table.insert(todo, name)
            plugins[theme.plugin] = true
        end
    end
    if #todo == 0 then return modes end

    -- lazy loads themes on ColorSchemePre, which is ignored below
    require("lazy").load({ plugins = vim.tbl_keys(plugins) })
    local before, background = current or vim.g.colors_name, vim.o.background
    local eventignore = vim.o.eventignore
    vim.o.eventignore = "all" -- no transparency, no saving, no other plugins reacting
    for _, name in ipairs(todo) do
        local dark, light = measure(name, "dark"), measure(name, "light")
        if dark and light then modes[name] = dark ~= light and "both" or dark end
    end
    vim.o.eventignore = eventignore
    load(before, background) -- with events, so transparency etc. are back
    settings.set("theme_modes", modes)
    return modes
end

local function pick_theme(mode, names, themes)
    local buf = vim.api.nvim_get_current_buf()
    local is_file = vim.bo[buf].buftype == "" and vim.api.nvim_buf_get_name(buf) ~= ""
    local cursor = vim.api.nvim_win_get_cursor(0)
    local items = {}
    for _, name in ipairs(names) do
        -- preview on the file being edited (at the cursor), else the theme's source
        local item = is_file and { text = name, buf = buf, pos = cursor } or { text = name, file = themes[name].file }
        if name == current then table.insert(items, 1, item) else table.insert(items, item) end
    end
    Snacks.picker.pick({
        title = mode == "dark" and "Dark themes" or "Light themes",
        items = items,
        format = "text",
        -- snacks' colorscheme preview, plus setting 'background' for two-mode themes
        preview = function(ctx)
            local state = ctx.preview.state
            if not state.colorscheme then
                state.colorscheme, state.background = current or vim.g.colors_name, vim.o.background
                ctx.preview.win:on("WinClosed", function()
                    vim.schedule(function()
                        if not state.colorscheme then return end -- confirmed
                        load(state.colorscheme, state.background)
                    end)
                end, { win = true })
            end
            vim.schedule(function() load(ctx.item.text, mode) end)
            Snacks.picker.preview.file(ctx)
        end,
        confirm = function(picker, item)
            picker.preview.state.colorscheme = nil
            picker:close()
            if not item then return end
            vim.schedule(function() load(item.text, mode) end)
        end,
    })
end

function M.pick()
    local themes = installed()
    local modes = classify(themes)
    local lists = { dark = {}, light = {} }
    for name in pairs(themes) do
        local m = modes[name]
        if m == "dark" or m == "both" then table.insert(lists.dark, name) end
        if m == "light" or m == "both" then table.insert(lists.light, name) end
    end
    table.sort(lists.dark)
    table.sort(lists.light)

    local items = {
        { text = "Dark", mode = "dark" },
        { text = "Light", mode = "light" },
    }
    if vim.o.background == "light" then items[1], items[2] = items[2], items[1] end
    Snacks.picker.pick({
        title = "Theme",
        items = items,
        preview = "none",
        layout = { preset = "select" },
        format = function(item)
            return { { item.text, "SnacksPickerLabel" }, { ("  %d themes"):format(#lists[item.mode]), "Comment" } }
        end,
        confirm = function(picker, item)
            picker:close()
            if item then
                vim.schedule(function() pick_theme(item.mode, lists[item.mode], themes) end)
            end
        end,
    })
end

return M
