return {
    -- Icons
    { "nvim-tree/nvim-web-devicons", lazy = true },

    -- Bufferline (tabs at top)
    {
        "akinsho/bufferline.nvim",
        event = "VeryLazy",
        dependencies = "nvim-tree/nvim-web-devicons",
        config = function()
            -- Look up a buffer's harpoon slot index, or nil if not pinned.
            local function harpoon_index_for(bufname)
                local ok, harpoon = pcall(require, "harpoon")
                if not ok or bufname == "" then
                    return nil
                end
                local relpath = vim.fn.fnamemodify(bufname, ":.")
                for i, item in ipairs(harpoon:list().items) do
                    if item.value == relpath or item.value == bufname then
                        return i
                    end
                end
                return nil
            end

            -- Expose globally so harpoon.lua can re-trigger a sort after add/remove.
            _G.bufferline_harpoon_sort = function(a, b)
                local ai = harpoon_index_for(a.path)
                local bi = harpoon_index_for(b.path)
                if ai and bi then
                    return ai < bi
                elseif ai then
                    return true
                elseif bi then
                    return false
                else
                    return a.id < b.id
                end
            end

            local function color(group, attr)
                local v = vim.api.nvim_get_hl(0, { name = group, link = false })[attr]
                return v and ("#%06x"):format(v) or nil
            end

            -- Color of the current mode: lualine's mode block when it's loaded,
            -- else a theme color per mode.
            local fallback = {
                i = "String", v = "Statement", V = "Statement", ["\22"] = "Statement",
                s = "Statement", S = "Statement", R = "Error", c = "Constant", t = "String",
            }
            local function mode_color()
                local ok, lualine_hl = pcall(require, "lualine.highlight")
                -- the mode block's bg; its fg in styles without blocks (minimal)
                local function mode_hl(attr)
                    return color("lualine_a" .. lualine_hl.get_mode_suffix(), attr)
                        or color("lualine_a_normal", attr)
                end
                local c = ok and (mode_hl("bg") or mode_hl("fg"))
                return c or color(fallback[vim.fn.mode():sub(1, 1)] or "Function", "fg")
            end

            require("bufferline").setup({
                options = {
                    mode = "buffers",
                    -- No separator blocks: tabs are plain text on the editor's
                    -- background, the current one marked by a bar in the mode's color.
                    separator_style = { "", "" },
                    indicator = { icon = "▎", style = "icon" },
                    modified_icon = "", -- buffers are auto-saved
                    tab_size = 14,
                    diagnostics_indicator = function(_, level)
                        local icons = { error = "\u{F057} ", warning = "\u{F071} " }
                        return icons[level] or ""
                    end,
                    always_show_bufferline = true,
                    -- shown or not by the Tabs UI setting (lua/ui/settings.lua)
                    auto_toggle_bufferline = false,
                    show_buffer_close_icons = false,
                    show_close_icon = false,
                    color_icons = true,
                    diagnostics = "nvim_lsp",
                    icon_pinned = "\u{F08D}",
                    show_duplicate_prefix = false,
                    sort_by = _G.bufferline_harpoon_sort,
                    -- Harpoon slot goes in the name, not `numbers`: bufferline pads
                    -- after the number even when it's empty, pushing unpinned tabs right.
                    name_formatter = function(buf)
                        local i = harpoon_index_for(buf.path)
                        return i and (i .. " " .. buf.name) or buf.name
                    end,
                    offsets = {
                        {
                            filetype = "oil",
                            text = "File Explorer",
                            text_align = "center",
                            separator = true,
                        },
                    },
                },
                -- Re-run on every :colorscheme (so it follows the theme and the
                -- transparency toggle, which lua/ui/theme.lua applies first) and on
                -- every mode change (see below).
                highlights = function(defaults)
                    local base = color("Normal", "bg") or "NONE"
                    local selected = color("CursorLine", "bg") or base
                    local dim = color("Comment", "fg")
                    local bright = color("Normal", "fg")

                    local hl = {}
                    for name in pairs(defaults.highlights) do
                        hl[name] = { bg = name:match("_selected$") and selected or base }
                    end
                    hl.fill = { bg = base }
                    hl.background = { fg = dim, bg = base }
                    hl.buffer_visible = { fg = dim, bg = base }
                    hl.buffer_selected = { fg = bright, bg = selected, bold = true, italic = false }
                    hl.indicator_selected = { fg = mode_color(), bg = selected }
                    hl.indicator_visible = { fg = base, bg = base }
                    hl.separator = { fg = base, bg = base }
                    hl.separator_visible = { fg = base, bg = base }
                    hl.separator_selected = { fg = base, bg = selected }
                    hl.offset_separator = { fg = dim, bg = base }
                    return hl
                end,
            })

            -- Recolor the current tab's bar on mode change. Set directly: bufferline
            -- sets its groups as `default`, which won't overwrite an existing one.
            vim.api.nvim_create_autocmd("ModeChanged", {
                group = vim.api.nvim_create_augroup("BufferlineModeColor", { clear = true }),
                callback = function()
                    local hl = vim.api.nvim_get_hl(0, { name = "BufferLineIndicatorSelected" })
                    local fg = mode_color()
                    if not fg or hl.fg == tonumber(fg:sub(2), 16) then return end
                    hl.fg = fg
                    hl.default = nil
                    vim.api.nvim_set_hl(0, "BufferLineIndicatorSelected", hl)
                end,
            })
        end,
    },
}
