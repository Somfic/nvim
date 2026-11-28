-- Wrap guide: a faint dotted line at the column code should wrap at, drawn as a
-- character instead of 'colorcolumn's solid block. The column is a UI setting
-- (<leader>ug, lua/ui/settings.lua).
return {
    {
        "lukas-reineke/virt-column.nvim",
        event = { "BufReadPost", "BufNewFile" },
        config = function()
            local column = require("ui.settings").get("guide", "100")
            -- faint: the theme's whitespace color, kept in step with theme switches
            local function hl()
                vim.api.nvim_set_hl(0, "VirtColumn", { link = "Whitespace" })
            end
            hl()
            vim.api.nvim_create_autocmd("ColorScheme", {
                group = vim.api.nvim_create_augroup("VirtColumnHl", { clear = true }),
                callback = hl,
            })
            require("virt-column").setup({
                char = "┊",
                virtcolumn = column == "off" and "" or column,
                highlight = "VirtColumn",
                exclude = {
                    filetypes = {
                        "help", "lazy", "mason", "oil", "neo-tree", "trouble", "markdown",
                        "snacks_dashboard", "snacks_picker_input", "snacks_picker_list",
                    },
                },
            })
        end,
    },
}
