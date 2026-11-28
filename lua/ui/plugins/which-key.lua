return {
    -- Which-key (keybinding hints)
    {
        "folke/which-key.nvim",
        event = "VeryLazy",
        config = function()
            local wk = require("which-key")
            wk.setup({
                preset = "modern",
                delay = 500,
            })
            pcall(wk.add, {
                { "<leader>b", group = "Debug" },
                { "<leader>c", group = "Code" },
                { "<leader>o", desc = "Outline" },
                { "<leader>d", group = "Diagnostics" },
                { "<leader>h", group = "Harpoon" },
                { "<leader>f", group = "Find" },
                { "<leader>g", group = "Goto" },
                { "<leader>gc", group = "Calls" },
                { "<leader>gp", group = "Peek" },
                { "<leader>s", group = "Session" },
                { "<leader>t", group = "Terminal" },
                { "<leader>u", group = "UI" },
                { "<leader>x", group = "Trouble" },
            })

            -- Collapse harpoon slot keybinds into a single display row.
            local harpoon_entries = {
                { "<leader>1", desc = "Harpoon slot 1..9" },
            }
            for i = 2, 9 do
                table.insert(harpoon_entries, { "<leader>" .. i, hidden = true })
            end
            pcall(wk.add, harpoon_entries)
        end,
    },
}
