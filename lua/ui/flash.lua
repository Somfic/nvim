-- Edit flashes: briefly highlight what a yank, paste, undo or redo touched.
--   animated  a fade (tiny-glimmer's animation library)
--   simple    a plain highlight that disappears
--   off       nothing
-- Set by the "Edit flashes" UI setting (lua/ui/settings.lua).
--
-- No keys are remapped (yanky, hlslens etc. keep theirs): the key that was typed
-- is noted, and when the buffer then changes, the range Neovim marks as changed
-- ('[ to ']) is flashed. Changes not made by those keys (formatting on save, ...)
-- don't flash.
local M = {}

M.mode = "animated"

local ns = vim.api.nvim_create_namespace("ui_flash")
local colors = { yank = "Search", put = "DiffAdd", redo = "DiffAdd", undo = "DiffChange" }
local triggers = { p = "put", P = "put", u = "undo", ["\18"] = "redo" } -- \18 = <C-r>
local pending -- what the last typed key would flash

local function color(group, attr)
    local v = vim.api.nvim_get_hl(0, { name = group, link = false })[attr]
    return v and ("#%06x"):format(v) or nil
end

local glimmer_ready = false
local function glimmer()
    if not glimmer_ready then
        -- only its animation library: none of its own key mappings or events
        require("tiny-glimmer").setup({
            overwrite = {
                auto_map = false,
                yank = { enabled = false },
                paste = { enabled = false },
                search = { enabled = false },
                undo = { enabled = false },
                redo = { enabled = false },
            },
        })
        glimmer_ready = true
    end
    return require("tiny-glimmer.lib")
end

-- The range between the '[ and '] marks, 0-indexed, end exclusive; nil if empty.
local function changed_range(linewise)
    local s = vim.api.nvim_buf_get_mark(0, "[")
    local e = vim.api.nvim_buf_get_mark(0, "]")
    if s[1] == 0 or e[1] == 0 then return nil end
    local last = vim.api.nvim_buf_get_lines(0, e[1] - 1, e[1], false)[1] or ""
    local range = {
        start_line = s[1] - 1,
        start_col = linewise and 0 or s[2],
        end_line = e[1] - 1,
        end_col = linewise and #last or math.min(e[2] + 1, #last),
    }
    if range.start_line == range.end_line and range.start_col >= range.end_col then return nil end
    return range
end

local function flash(kind, linewise)
    if M.mode == "off" then return end
    local range = changed_range(linewise)
    if not range then return end
    local group = colors[kind]
    if M.mode == "simple" then
        vim.hl.range(0, ns, group, { range.start_line, range.start_col }, { range.end_line, range.end_col },
            { timeout = 300 })
        return
    end
    local from = color(group, "bg") or color(group, "fg")
    local to = color("Normal", "bg") or color("CursorLine", "bg") or "#000000"
    if not from then return end
    pcall(function()
        glimmer().create_animation({
            range = range,
            duration = 450,
            from_color = from,
            to_color = to,
            easing = "outQuad",
        })
    end)
end

vim.on_key(function(_, typed)
    if typed and typed ~= "" and vim.api.nvim_get_mode().mode == "n" then
        pending = triggers[typed] -- any other key forgets the last one
    end
end, vim.api.nvim_create_namespace("ui_flash_keys"))

local group = vim.api.nvim_create_augroup("UiFlash", { clear = true })
vim.api.nvim_create_autocmd("TextChanged", {
    group = group,
    callback = function()
        if not pending then return end
        local kind = pending
        pending = nil
        flash(kind, kind == "put" and vim.fn.getregtype(vim.v.register):sub(1, 1) == "V")
    end,
})
vim.api.nvim_create_autocmd("TextYankPost", {
    group = group,
    callback = function()
        if vim.v.event.operator ~= "y" then return end -- not deletes
        flash("yank", vim.v.event.regtype:sub(1, 1) == "V")
    end,
})

return M
