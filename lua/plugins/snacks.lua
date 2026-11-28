-- snacks.nvim: picker, notifications, vim.ui.input/select, indent guides, smooth scroll,
-- lazygit, terminals

-- If a picker is opened from a floating window (e.g. the launch oil float), close the
-- float first so the chosen file opens in a normal window instead of inside the float.
-- `source` is a picker name or a function.
local function pick(source, opts)
    return function()
        if vim.api.nvim_win_get_config(0).relative ~= "" then
            pcall(vim.api.nvim_win_close, 0, false)
        end
        if type(source) == "function" then
            source()
        else
            Snacks.picker[source](opts)
        end
    end
end

-- Find files, fuzzy matching on the file name only (the directory is still shown)
local function find_files()
    Snacks.picker.files({
        transform = function(item)
            item.text = vim.fs.basename(item.file)
        end,
    })
end

local function workspace_symbols()
    for _, client in ipairs(vim.lsp.get_clients({ bufnr = 0 })) do
        if client:supports_method("workspace/symbol") then
            return Snacks.picker.lsp_workspace_symbols()
        end
    end
    vim.notify("No LSP workspace/symbol support — falling back to live grep", vim.log.levels.INFO)
    Snacks.picker.grep()
end

--- f: fuzzy search in the file, laid out per the Search look UI setting
local function fuzzy_search()
    Snacks.picker.lines({ title = "Search", layout = require("ui.settings").search_layout() })
end

--- / as a picker like f, but exact (not fuzzy): matching lines previewed in place.
--- Confirming also makes the query Vim's search pattern, so n/N, the match
--- highlights and hlslens' counter carry on from there.
local function search()
    Snacks.picker.lines({
        title = "Search",
        layout = require("ui.settings").search_layout(),
        matcher = { fuzzy = false },
        confirm = function(picker, item)
            local query = picker.input.filter.pattern
            Snacks.picker.actions.jump(picker, item, { name = "jump" })
            if query == "" then return end
            -- literal (\V); 'ignorecase' + 'smartcase' apply as for a typed /
            vim.fn.setreg("/", "\\V" .. query:gsub("\\", "\\\\"))
            vim.fn.histadd("search", vim.fn.getreg("/"))
            vim.v.hlsearch = 1
            pcall(function() require("hlslens").start() end)
        end,
    })
end

return {
    "folke/snacks.nvim",
    priority = 1000,
    lazy = false,
    keys = {
        { "<leader>ff", pick(find_files),          desc = "Find files" },
        { "<leader>fg", pick("grep"),              desc = "Live grep" },
        { "<leader>fb", pick("buffers"),           desc = "Find buffers" },
        { "<leader>fh", pick(fuzzy_search),        desc = "Fuzzy find in buffer" },
        -- normal mode only: after an operator (df, d/, ...) and in visual mode f and
        -- / are still Vim's own
        { "f",          pick(fuzzy_search),        desc = "Search in file (fuzzy)" },
        { "/",          pick(search),              desc = "Search in file (exact)" },
        { "<leader>fs", pick("lsp_symbols"),       desc = "Document symbols" },
        { "<leader>fw", pick("grep_word"),         desc = "Grep word under cursor", mode = { "n", "x" } },
        { "<leader>fS", pick(workspace_symbols),   desc = "Workspace symbols (LSP, fallback live grep)" },
        { "<leader>fr", pick("recent"),            desc = "Recent files" },
        { "<leader>f.", pick("resume"),            desc = "Resume last picker" },
        { "<leader>fk", pick("keymaps"),           desc = "Find keymaps" },
        { "<leader>uc", function() require("ui.theme").pick() end, desc = "Theme: dark/light, then live preview" },
        { "gg",         function() Snacks.lazygit() end, desc = "LazyGit" },
        { "<leader>gg", function() Snacks.lazygit() end, desc = "LazyGit" },
        { "<leader>n",  function() Snacks.notifier.show_history() end, desc = "Notification history" },
    },
    opts = {
        bigfile = { enabled = true },
        picker = {
            enabled = true,
            ui_select = true, -- code actions etc.
            -- list left, preview right, at any width (snacks stacks them when the
            -- editor is under 120 columns)
            layout = { preset = "default", cycle = true },
            formatters = {
                file = { filename_first = true }, -- name first, directory dimmed after it
            },
            win = {
                input = {
                    keys = {
                        ["<Tab>"] = { "list_down", mode = { "i", "n" } },
                        ["<S-Tab>"] = { "list_up", mode = { "i", "n" } },
                        ["<C-c>"] = { "cancel", mode = { "i", "n" } },
                        ["q"] = "cancel",
                        ["l"] = "confirm",
                        ["h"] = "edit_split",
                    },
                },
                list = {
                    keys = {
                        ["<Tab>"] = "list_down",
                        ["<S-Tab>"] = "list_up",
                        ["l"] = "confirm",
                        ["h"] = "edit_split",
                    },
                },
            },
        },
        notifier = {
            enabled = true,
            timeout = 3000,
            style = "compact",
            top_down = true,
        },
        input = { enabled = true },
        indent = {
            enabled = true,
            indent = { enabled = false }, -- only the current scope, like mini.indentscope
            scope = { enabled = true, char = "│" },
            animate = { duration = { step = 10, total = 80 } },
            filter = function(buf)
                return vim.bo[buf].buftype == "" and vim.g.snacks_indent ~= false and vim.b[buf].snacks_indent ~= false
            end,
        },
        scroll = {
            enabled = true,
            animate = { duration = { step = 15, total = 150 }, easing = "outQuad" },
        },
        lazygit = { enabled = true },
        terminal = { enabled = true },
        styles = {
            lazygit = { width = 0, height = 0 }, -- fullscreen (0 = full size)
            notification = { border = true }, -- true: follow 'winborder' (lua/ui/settings.lua)
            input = { border = true },
        },
    },
    config = function(_, opts)
        require("snacks").setup(opts)

        -- Line rows (f, /, r) number lines as the Line numbers UI setting does,
        -- relative to where the cursor was when the picker opened
        Snacks.picker.format.lines = function(item, picker)
            if not picker.ui_cursor then
                picker.ui_cursor = vim.api.nvim_win_get_cursor(picker.main)[1]
            end
            local ret = {}
            local number = require("ui.settings").line_number(item.idx, picker.ui_cursor)
            local offset = 0
            if number then
                local width = #tostring(vim.api.nvim_buf_line_count(item.buf))
                local text = Snacks.picker.util.align(number, width, { align = "right" })
                ret[#ret + 1] = { text, "LineNr", virtual = true }
                ret[#ret + 1] = { "  ", virtual = true }
                offset = #text + 2
            end
            ret[#ret + 1] = { item.text }
            for _, extmark in ipairs(item.highlights or {}) do
                extmark = vim.deepcopy(extmark)
                if type(extmark[1]) ~= "string" then
                    extmark.col = extmark.col + offset
                    if extmark.end_col then extmark.end_col = extmark.end_col + offset end
                end
                ret[#ret + 1] = extmark
            end
            return ret
        end

        -- File rows show the name, then the directory right-aligned at the far edge
        -- (snacks puts it straight after the name). Not for rows that go on to show
        -- text (grep matches, LSP results), which the directory would cover.
        local filename = Snacks.picker.format.filename
        Snacks.picker.format.filename = function(item, picker)
            local ret = filename(item, picker)
            if item.line then return ret end
            for _, part in ipairs(ret) do
                if part.resolve then
                    local resolve = part.resolve
                    part.resolve = function(max_width)
                        local out = {}
                        for _, p in ipairs(resolve(max_width)) do
                            if p[2] == "SnacksPickerDir" then
                                out[#out + 1] = {
                                    col = 0,
                                    virt_text = { { p[1], "SnacksPickerDir" }, { " " } },
                                    virt_text_pos = "right_align",
                                    hl_mode = "combine",
                                }
                            else
                                out[#out + 1] = p
                            end
                        end
                        return out
                    end
                end
            end
            return ret
        end
    end,
}
