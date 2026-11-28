-- Statusline, in one of a few styles (<leader>us picks one with live preview; the
-- choice is remembered across restarts). Every style uses the colorscheme's own
-- lualine colors, so it follows theme switches.
local c = require("config")

local state_file = vim.fn.stdpath("state") .. "/statusline"

local styles = {
    classic = "Blocks with thin dividers",
    bubbles = "Rounded pills, open middle",
    slanted = "Powerline slants",
    minimal = "No backgrounds, mode and file in color",
}
local order = { "minimal", "bubbles", "slanted", "classic" }

local function read_style()
    local f = io.open(state_file, "r")
    local style = f and vim.trim(f:read("*a"))
    if f then f:close() end
    return styles[style] and style or "minimal"
end

local current = read_style()

-- The colorscheme's lualine theme (or one derived from it), reshaped per style:
-- bubbles keeps backgrounds only on the mode and clock pills, minimal drops all
-- of them and shows the mode, file name and file type as text in the mode's color.
local function theme(style)
    package.loaded["lualine.themes.auto"] = nil -- it's computed once on require
    local t = vim.deepcopy(require("lualine.themes.auto"))
    for _, mode in pairs(t) do
        if style == "bubbles" then
            -- only the mode and clock are pills; everything between sits on the bar
            for name, section in pairs(mode) do
                if name ~= "a" and name ~= "z" then section.bg = "None" end
            end
        elseif style == "minimal" then
            local color = mode.a.bg
            for _, section in pairs(mode) do
                section.bg = "None"
            end
            -- mode, file name and file type all in the mode's color
            mode.a = { fg = color, bg = "None", gui = "bold" }
            mode.c = { fg = color, bg = "None" }
            mode.x = { fg = color, bg = "None" }
        end
    end
    return t
end

local debug = {
    function() return "\u{F188} DEBUG" end,
    cond = function() return vim.g.dap_stopped == true end,
    color = { fg = "#ffffff", bg = "#e03131", gui = "bold" },
}
local clock = { function() return os.date("%H:%M") end, icon = "\u{F017}" }

local function setup(style)
    local section_sep, component_sep = { left = "", right = "" }, { left = "│", right = "│" }
    local mode = { "mode" }
    local last = vim.deepcopy(clock)

    if style == "bubbles" then
        -- Nerd Font glyphs as escapes, so editors and tools can't drop them
        local pill = { left = "\u{E0B6}", right = "\u{E0B4}" }
        section_sep, component_sep = { left = "", right = "" }, { left = "", right = "" }
        mode.separator, last.separator = pill, pill
    elseif style == "slanted" then
        section_sep = { left = "\u{E0BC}", right = "\u{E0BA}" }
        component_sep = { left = "\u{E0BD}", right = "\u{E0BB}" }
    elseif style == "minimal" then
        component_sep = { left = "", right = "" }
    end

    require("lualine").setup({
        options = {
            theme = theme(style),
            component_separators = component_sep,
            section_separators = section_sep,
            globalstatus = true, -- single statusline for all windows
        },
        sections = {
            lualine_a = { mode, debug },
            lualine_b = { "branch", "diff", "diagnostics" },
            lualine_c = { { "filename", path = 1, symbols = { modified = "●", readonly = "\u{F023}" } } },
            lualine_x = { "filetype" },
            lualine_y = { "location" },
            lualine_z = { last },
        },
    })
    -- bufferline's tab marker takes the mode color from lualine
    vim.api.nvim_exec_autocmds("ModeChanged", { modeline = false })
end

local function save(style)
    current = style
    local f = io.open(state_file, "w")
    if f then
        f:write(style)
        f:close()
    end
end

local function pick()
    local before = current
    local items = {}
    for _, style in ipairs(order) do
        table.insert(items, { text = style, desc = styles[style] })
    end
    require("ui.select")({
        title = "Statusline",
        items = items,
        current = current,
        preview = function(item) setup(item.text) end,
        confirm = function(item) save(item.text) end,
        cancel = function() setup(before) end,
    })
end

return {
    {
        "nvim-lualine/lualine.nvim",
        enabled = c.statusline,
        lazy = false, -- `keys` would otherwise defer it to the first <leader>us
        dependencies = { "nvim-tree/nvim-web-devicons" },
        keys = {
            { "<leader>us", pick, desc = "Statusline style (live preview)" },
        },
        config = function()
            setup(current)
            -- the theme is a table, not "auto", so rebuild it for each colorscheme
            -- (scheduled: after lua/ui/theme.lua has applied transparency)
            vim.api.nvim_create_autocmd("ColorScheme", {
                group = vim.api.nvim_create_augroup("LualineStyle", { clear = true }),
                callback = function() vim.schedule(function() setup(current) end) end,
            })
        end,
    },
}
