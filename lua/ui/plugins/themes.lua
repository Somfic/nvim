return {
    -- Themes: all installed so the picker (<leader>uc) can switch between them, and
    -- loaded on demand (lazy loads a theme plugin on :colorscheme). Which
    -- one is applied, and whether it is made transparent, is decided in lua/ui/theme.lua.
    {
        "vague2k/vague.nvim",
        lazy = true, -- loaded by :colorscheme
        config = function()
            require("vague").setup({
                transparent = false, -- transparency is a toggle in lua/ui/theme.lua (<leader>ut)
                style = {
                    boolean = "none",
                    number = "none",
                    float = "none",
                    error = "none",
                    comments = "italic",
                    conditionals = "none",
                    functions = "none",
                    headings = "bold",
                    operators = "none",
                    strings = "none",
                    variables = "none",
                },
            })
        end,
    },

    {
        "tiagovla/tokyodark.nvim",
        lazy = true,
        config = function()
            require("tokyodark").setup({
                transparent_background = false, -- see lua/ui/theme.lua
                gamma = 1.00,
                styles = {
                    comments = { italic = true },
                    keywords = { italic = false },
                    identifiers = { italic = false },
                    functions = {},
                    variables = {},
                },
            })
        end,
    },

    {
        "catppuccin/nvim",
        name = "catppuccin",
        lazy = true,
        config = function()
            require("catppuccin").setup({
                flavour = "mocha", -- latte, frappe, macchiato, mocha
                transparent_background = false, -- see lua/ui/theme.lua
                auto_integrations = true, -- theme the plugins lazy has installed
                styles = {
                    comments = { "italic" },
                    conditionals = {},
                },
            })
        end,
    },

    -- More themes, on their defaults (each ships several variants in the picker)
    { "folke/tokyonight.nvim", lazy = true },             -- tokyonight-night/storm/moon/day
    { "rebelot/kanagawa.nvim", lazy = true },             -- kanagawa-wave/dragon/lotus
    { "rose-pine/neovim", name = "rose-pine", lazy = true }, -- rose-pine-main/moon/dawn
    { "EdenEast/nightfox.nvim", lazy = true },            -- nightfox, carbonfox, nordfox, terafox, duskfox, ...
    { "sainnhe/gruvbox-material", lazy = true },
    { "sainnhe/everforest", lazy = true },
    { "navarasu/onedark.nvim", lazy = true },
    { "AlexvZyl/nordic.nvim", lazy = true },
    { "scottmckendry/cyberdream.nvim", lazy = true },
    { "nyoom-engineering/oxocarbon.nvim", lazy = true },
    { "craftzdog/solarized-osaka.nvim", lazy = true },
    { "projekt0n/github-nvim-theme", name = "github-theme", lazy = true }, -- github_dark, github_dark_dimmed, ...
    { "Shatur/neovim-ayu", lazy = true },                 -- ayu-dark/mirage/light
    -- its variants (bamboo-multiplex, ...) need setup() to have run
    { "ribru17/bamboo.nvim", lazy = true, config = function() require("bamboo").setup({}) end },
    { "savq/melange-nvim", lazy = true },
    { "Mofiqul/dracula.nvim", lazy = true },
    { "dgox16/oldworld.nvim", lazy = true },
    { "olivercederborg/poimandres.nvim", lazy = true },
    { "Mofiqul/vscode.nvim", lazy = true },
}
