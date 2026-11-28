-- Right edge of each window: a VS Code style minimap (neominimap), a slim
-- scrollbar (satellite), or nothing. Both mark diagnostics, git changes and search
-- hits. <leader>um picks one with live preview; remembered across restarts.
local state_file = vim.fn.stdpath("state") .. "/right_gutter"

local modes = {
    { text = "minimap", desc = "Code overview, VS Code style" },
    { text = "compact", desc = "Slim scrollbar" },
    { text = "none", desc = "Nothing" },
}

local function read_mode()
    local f = io.open(state_file, "r")
    if not f then return "compact" end
    local mode = vim.trim(f:read("*a"))
    f:close()
    if mode == "scrollbar" then return "compact" end -- its old name
    for _, m in ipairs(modes) do
        if m.text == mode then return mode end
    end
    return "compact"
end

local mode = read_mode()

local function apply(m)
    if m == "minimap" then
        pcall(vim.cmd, "SatelliteDisable")
        vim.cmd("Neominimap Enable")
    elseif m == "compact" then
        vim.cmd("Neominimap Disable")
        pcall(vim.cmd, "SatelliteEnable")
    else
        vim.cmd("Neominimap Disable")
        pcall(vim.cmd, "SatelliteDisable")
    end
end

local function pick()
    local before = mode
    require("ui.select")({
        title = "Right gutter",
        items = modes,
        current = mode,
        preview = function(item) apply(item.text) end,
        confirm = function(item)
            mode = item.text
            local f = io.open(state_file, "w")
            if f then
                f:write(mode)
                f:close()
            end
        end,
        cancel = function() apply(before) end,
    })
end

return {
    {
        "lewis6991/satellite.nvim",
        event = "VeryLazy",
        config = function()
            require("satellite").setup({
                winblend = 0,
                handlers = {
                    marks = { enable = false },
                    -- deletions as the same bar as additions/changes, told apart by colour
                    gitsigns = { signs = { add = "│", change = "│", delete = "│" } },
                },
            })
            if mode ~= "compact" then vim.cmd("SatelliteDisable") end
        end,
    },

    {
        "Isrothy/neominimap.nvim",
        version = "v3.x.x",
        lazy = false, -- does its own lazy loading
        keys = {
            { "<leader>um", pick, desc = "Minimap / scrollbar (live preview)" },
        },
        init = function()
            vim.g.neominimap = {
                auto_enable = mode == "minimap",
                layout = "float",
                float = {
                    minimap_width = 16,
                    window_border = "none",
                },
                exclude_filetypes = {
                    "help", "bigfile", "lazy", "mason", "oil", "neo-tree", "trouble",
                    "snacks_dashboard", "snacks_picker_input", "snacks_picker_list",
                },
                diagnostic = { enabled = true }, -- errors/warnings as coloured lines
                -- git changes as bars, like the sign column (lua/plugins/git.lua)
                git = {
                    enabled = true,
                    mode = "icon",
                    icon = { add = "│ ", change = "│ ", delete = "│ " },
                },
                search = { enabled = true },
            }
        end,
    },
}
