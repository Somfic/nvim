-- Font picker (<leader>uf). The font belongs to the terminal, so each one is
-- driven its own way:
--
-- The picker previews each font live as you move through it; <Esc> puts the old
-- one back.
--
-- kitty: reload its config with a `font_family` override over remote control (the
--   same socket lua/ui/kitty.lua uses; the `nvim` password must allow
--   `load-config`). Lasts until kitty restarts; kitty-wide, as kitty's font is.
-- iTerm2: fonts can't be set from outside, only profiles. Picking writes a
--   "Neovim Font" dynamic profile (your profile plus the chosen font) and switches
--   the session to it. The profile stays, so the font sticks in that session.
local M = {}

local iterm_dir = vim.fn.expand("~/Library/Application Support/iTerm2/DynamicProfiles")
local iterm_file = iterm_dir .. "/nvim-font.json"
local iterm_name = "Neovim Font"

local function terminal()
    if vim.env.KITTY_WINDOW_ID and vim.env.KITTY_LISTEN_ON and vim.fn.executable("kitty") == 1 then
        return "kitty"
    elseif vim.env.TERM_PROGRAM == "iTerm.app" or vim.env.LC_TERMINAL == "iTerm2" then
        return "iterm"
    end
end

local function notify(msg, level)
    vim.notify(msg, level or vim.log.levels.INFO, { title = "Font" })
end

-- Monospace families. kitty lists only the fonts it can use; elsewhere ask macOS
-- for fixed-pitch families. Returns { { name = family, ps = postscript name } }.
local function list_fonts(term)
    local fonts = {}
    if term == "kitty" then
        local out = vim.system({ "kitty", "+list-fonts" }, { text = true }):wait()
        for line in (out.stdout or ""):gmatch("[^\n]+") do
            if not line:match("^%s") then table.insert(fonts, { name = line }) end
        end
    else
        local script = [[
            ObjC.import("AppKit");
            const fm = $.NSFontManager.sharedFontManager, out = [];
            for (const f of ObjC.deepUnwrap(fm.availableFontFamilies)) {
                const m = ObjC.deepUnwrap(fm.availableMembersOfFontFamily(f)) || [];
                const reg = m.find(x => x[1] == "Regular") || m[0];
                if (reg && (reg[3] & 1024)) out.push(f + "\t" + reg[0]); // NSFixedPitchFontMask
            }
            out.join("\n")]]
        local out = vim.system({ "osascript", "-l", "JavaScript", "-e", script }, { text = true }):wait()
        for line in (out.stdout or ""):gmatch("[^\n]+") do
            local name, ps = line:match("^(.-)\t(.+)$")
            if name then table.insert(fonts, { name = name, ps = ps }) end
        end
    end
    return fonts
end

-- font_family override, or nil to reload kitty's own config (its configured font)
local function kitty_set(font)
    local cmd = { "kitty", "@", "--to", vim.env.KITTY_LISTEN_ON, "--password=nvim", "load-config" }
    if font then vim.list_extend(cmd, { "--override", "font_family=" .. font.name }) end
    vim.system(cmd, { text = true }, function(res)
        vim.schedule(function()
            if res.code ~= 0 then
                return notify("kitty: " .. vim.trim(res.stderr or ""), vim.log.levels.WARN)
            end
            -- the reload resets padding/opacity; let ui/kitty.lua put them back
            vim.api.nvim_exec_autocmds("User", { pattern = "ThemeApplied" })
        end)
    end)
end

local function read_json(path)
    local f = io.open(path, "r")
    if not f then return nil end
    local ok, data = pcall(vim.json.decode, f:read("*a"))
    f:close()
    return ok and data or nil
end

-- "PostScriptName Size" of an iTerm profile, from its preferences
local function iterm_profile_font(name)
    local plist = vim.fn.expand("~/Library/Preferences/com.googlecode.iterm2.plist")
    local out = vim.system({ "plutil", "-extract", "New Bookmarks", "json", "-o", "-", plist },
        { text = true }):wait()
    local ok, profiles = pcall(vim.json.decode, out.stdout or "")
    for _, p in ipairs(ok and profiles or {}) do
        if p.Name == name then return p["Normal Font"] end
    end
end

local function iterm_send(seq)
    if vim.env.TMUX then seq = "\27Ptmux;" .. seq:gsub("\27", "\27\27") .. "\27\\" end
    vim.api.nvim_ui_send(seq)
end

local iterm_active -- profile this session is on, as far as we know

local function iterm_switch(profile)
    iterm_active = profile
    iterm_send("\27]1337;SetProfile=" .. profile .. "\7")
end

local function iterm_write(text)
    vim.fn.mkdir(iterm_dir, "p")
    local f = assert(io.open(iterm_file, "w"))
    f:write(text)
    f:close()
end

local function iterm_set(font)
    -- Base it on the profile the session started with (kept from the last pick,
    -- since after one the session's profile is our own).
    local existing = read_json(iterm_file)
    local prev = existing and existing.Profiles and existing.Profiles[1] or {}
    local parent = prev["Dynamic Profile Parent Name"]
    if not parent then
        parent = vim.env.ITERM_PROFILE ~= iterm_name and vim.env.ITERM_PROFILE or "Default"
    end
    local size = (prev["Normal Font"] or iterm_profile_font(parent) or ""):match("(%d+%.?%d*)$") or "12"

    -- Icons: a font without Nerd Font glyphs gets them from Symbols Nerd Font,
    -- iTerm's "non-ASCII font" (kitty falls back to its bundled copy by itself)
    local nerd = font.name:find("Nerd Font") or font.ps:find("NF[MP]?%-") or font.ps:find("NF[MP]?$")
    iterm_write(vim.json.encode({
        Profiles = { {
            Name = iterm_name,
            Guid = "nvim-font-picker",
            ["Dynamic Profile Parent Name"] = parent,
            ["Normal Font"] = font.ps .. " " .. size,
            ["Use Non-ASCII Font"] = not nerd,
            ["Non Ascii Font"] = "SymbolsNFM " .. size,
        } },
    }))
    -- iTerm reloads the file on its own; (re)select the profile once it has, which
    -- also applies the change if the session is already on it
    vim.defer_fn(function() iterm_switch(iterm_name) end, 400)
end

-- The font in effect now, as far as we can tell (only iTerm can say), and a
-- function that puts it back.
local function snapshot(term)
    if term == "kitty" then
        return nil, function() kitty_set(nil) end
    end
    local f = io.open(iterm_file, "r")
    local saved = f and f:read("*a")
    if f then f:close() end
    local profile = iterm_active or vim.env.ITERM_PROFILE or "Default"
    local font = profile == iterm_name and saved and (vim.json.decode(saved).Profiles[1]["Normal Font"])
        or iterm_profile_font(profile)
    return font and font:match("^(%S+)"), function()
        if saved then iterm_write(saved) end
        vim.defer_fn(function() iterm_switch(profile) end, 400)
    end
end

function M.pick()
    local term = terminal()
    if not term then
        return notify("Font picking works in kitty and iTerm2 only", vim.log.levels.WARN)
    end
    local fonts = list_fonts(term)
    if #fonts == 0 then
        return notify("No monospace fonts found", vim.log.levels.WARN)
    end
    local current_ps, restore = snapshot(term)
    local set = term == "kitty" and kitty_set or iterm_set

    -- current font first, so opening the picker previews no change
    local items = {}
    for _, font in ipairs(fonts) do
        local item = { text = font.name, font = font }
        if current_ps and font.ps == current_ps then
            table.insert(items, 1, item)
        else
            table.insert(items, item)
        end
    end

    -- live preview, debounced so scrolling through doesn't reload on every step
    local timer = assert(vim.uv.new_timer())
    local shown = items[1].font
    local confirmed = false
    Snacks.picker.pick({
        title = "Font",
        items = items,
        format = "text",
        preview = "none",
        layout = { preset = "select" },
        on_change = function(_, item)
            if not item or item.font == shown then return end
            timer:start(250, 0, vim.schedule_wrap(function()
                shown = item.font
                set(item.font)
            end))
        end,
        confirm = function(picker, item)
            confirmed = true
            timer:stop()
            picker:close()
            if item and item.font ~= shown then set(item.font) end
            if item then notify(item.font.name) end
        end,
        on_close = function()
            timer:stop()
            timer:close()
            if not confirmed and shown ~= items[1].font then restore() end
        end,
    })
end
vim.keymap.set("n", "<leader>uf", M.pick, { desc = "Font" })

return M
