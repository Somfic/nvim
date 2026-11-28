-- r: replace in this file, in two pickers like f and / (lua/plugins/snacks.lua):
--   1. what to replace: matching lines, exact (not fuzzy), previewed in place;
--      starts from the highlighted search, else the word under the cursor
--   2. what to replace it with: each matching line shown as it will become while
--      you type; <CR> replaces all of them (one undo step)
-- Literal text, no patterns; case follows 'smartcase' (lowercase: any case).
local M = {}

-- Byte ranges of `query` in `line`, case-insensitively unless `exact`
local function find_all(line, query, exact)
    local hay, needle = line, query
    if not exact then hay, needle = line:lower(), query:lower() end
    local ranges, from = {}, 1
    while true do
        local s, e = hay:find(needle, from, true)
        if not s then break end
        table.insert(ranges, { s, e })
        from = e + 1
    end
    return ranges
end

-- `line` with each range replaced; also the new ranges of the replacements
local function replace_line(line, ranges, with)
    local out, marks, last = {}, {}, 1
    local len = 0
    for _, r in ipairs(ranges) do
        local before = line:sub(last, r[1] - 1)
        table.insert(out, before)
        len = len + #before
        table.insert(marks, { len, len + #with })
        table.insert(out, with)
        len = len + #with
        last = r[2] + 1
    end
    table.insert(out, line:sub(last))
    return table.concat(out), marks
end

local function replace_with(buf, query, cursor)
    local exact = query:find("%u") ~= nil
    local lines = vim.api.nvim_buf_get_lines(buf, 0, -1, false)
    local matches = {} -- lnum -> ranges
    local count = 0
    for lnum, line in ipairs(lines) do
        local ranges = find_all(line, query, exact)
        if #ranges > 0 then
            matches[lnum] = ranges
            count = count + #ranges
        end
    end
    if count == 0 then
        return vim.notify("No matches for " .. query, vim.log.levels.WARN, { title = "Replace" })
    end

    Snacks.picker.pick({
        title = ("Replace %s (%d) with"):format(query, count),
        live = true, -- what's typed is the replacement, not a filter
        layout = require("ui.settings").search_layout(),
        finder = function(_, ctx)
            local with = ctx.filter.search
            local items = {}
            for lnum, ranges in pairs(matches) do
                local text, marks = replace_line(lines[lnum], ranges, with)
                table.insert(items, {
                    text = text,
                    marks = marks,
                    buf = buf,
                    pos = { lnum, ranges[1][1] - 1 },
                })
            end
            table.sort(items, function(a, b) return a.pos[1] < b.pos[1] end)
            return items
        end,
        format = function(item)
            local ret, offset = {}, 0
            -- numbered as the Line numbers UI setting does, like the f picker
            local number = require("ui.settings").line_number(item.pos[1], cursor)
            if number then
                local text = Snacks.picker.util.align(number, #tostring(#lines), { align = "right" })
                ret[#ret + 1] = { text, "LineNr", virtual = true }
                ret[#ret + 1] = { "  ", virtual = true }
                offset = #text + 2
            end
            ret[#ret + 1] = { item.text }
            for _, m in ipairs(item.marks) do
                if m[2] > m[1] then
                    table.insert(ret, { col = m[1] + offset, end_col = m[2] + offset, hl_group = "DiffAdd" })
                end
            end
            return ret
        end,
        confirm = function(picker)
            local with = picker.input.filter.search
            picker:close()
            local first = true
            for lnum, ranges in pairs(matches) do
                local text = replace_line(lines[lnum], ranges, with)
                if not first then pcall(vim.cmd.undojoin) end
                vim.api.nvim_buf_set_lines(buf, lnum - 1, lnum, false, { text })
                first = false
            end
            vim.notify(("Replaced %d × %s → %s"):format(count, query, with), vim.log.levels.INFO,
                { title = "Replace" })
        end,
    })
end

function M.open()
    local buf = vim.api.nvim_get_current_buf()
    local cursor = vim.api.nvim_win_get_cursor(0)[1]
    -- the highlighted search if it's plain text (as / leaves it), else the word
    local initial = vim.fn.expand("<cword>")
    local last = vim.fn.getreg("/")
    if vim.v.hlsearch == 1 and last ~= "" then
        initial = last:gsub("^\\V", "")
    end
    Snacks.picker.lines({
        title = "Replace",
        layout = require("ui.settings").search_layout(),
        matcher = { fuzzy = false },
        pattern = initial,
        confirm = function(picker)
            local query = picker.input.filter.pattern
            picker:close()
            if query ~= "" then
                vim.schedule(function() replace_with(buf, query, cursor) end)
            end
        end,
    })
end

-- R: the same across the project (ripgrep: .gitignore respected). Step 1 is a live
-- grep, step 2 lists every affected line of every file as it will become; <CR>
-- replaces and saves each file (without formatting, so only the replacement changes).

-- What the search would start from: the highlighted search, else the word
local function initial_query()
    local last = vim.fn.getreg("/")
    if vim.v.hlsearch == 1 and last ~= "" then return (last:gsub("^\\V", "")) end
    return vim.fn.expand("<cword>")
end

-- Every line containing `query`: { file, lnum, line }, by file and line
local function grep_all(query)
    local out = vim.system({
        "rg", "--fixed-strings", "--smart-case", "--line-number", "--no-heading",
        "--color=never", "--", query,
    }, { text = true, cwd = vim.fn.getcwd() }):wait()
    local found = {}
    for row in (out.stdout or ""):gmatch("[^\n]+") do
        local file, lnum, line = row:match("^(.-):(%d+):(.*)$")
        if file then table.insert(found, { file = file, lnum = tonumber(lnum), line = line }) end
    end
    table.sort(found, function(a, b)
        if a.file ~= b.file then return a.file < b.file end
        return a.lnum < b.lnum
    end)
    return found
end

local function replace_all_with(query)
    local exact = query:find("%u") ~= nil
    local found, count, files = grep_all(query), 0, {}
    for _, f in ipairs(found) do
        f.ranges = find_all(f.line, query, exact)
        count = count + #f.ranges
        files[f.file] = true
    end
    local nfiles = vim.tbl_count(files)
    if count == 0 then
        return vim.notify("No matches for " .. query, vim.log.levels.WARN, { title = "Replace" })
    end

    Snacks.picker.pick({
        title = ("Replace %s (%d in %d files) with"):format(query, count, nfiles),
        live = true, -- what's typed is the replacement, not a filter
        layout = require("ui.settings").search_layout(),
        finder = function(_, ctx)
            local with = ctx.filter.search
            local items = {}
            for _, f in ipairs(found) do
                local text, marks = replace_line(f.line, f.ranges, with)
                table.insert(items, {
                    text = text,
                    marks = marks,
                    file = f.file,
                    pos = { f.lnum, f.ranges[1][1] - 1 },
                })
            end
            return items
        end,
        format = function(item)
            local name = vim.fn.fnamemodify(item.file, ":t")
            local where = ":" .. item.pos[1] .. "  "
            local ret = {
                { name, "SnacksPickerFile" },
                { where, "LineNr" },
                { item.text },
            }
            local offset = #name + #where
            for _, m in ipairs(item.marks) do
                if m[2] > m[1] then
                    table.insert(ret, { col = m[1] + offset, end_col = m[2] + offset, hl_group = "DiffAdd" })
                end
            end
            -- the directory at the far edge, as file pickers show it
            local dir = vim.fn.fnamemodify(item.file, ":h")
            if dir ~= "." then
                table.insert(ret, {
                    col = 0,
                    virt_text = { { dir, "SnacksPickerDir" }, { " " } },
                    virt_text_pos = "right_align",
                    hl_mode = "combine",
                })
            end
            return ret
        end,
        confirm = function(picker)
            local with = picker.input.filter.search
            picker:close()
            -- by file: replace in the buffer (loading it if needed), then save it
            local by_file = {}
            for _, f in ipairs(found) do
                by_file[f.file] = by_file[f.file] or {}
                table.insert(by_file[f.file], f.lnum)
            end
            local done, failed = 0, {}
            for file, lnums in pairs(by_file) do
                local ok, err = pcall(function()
                    local buf = vim.fn.bufadd(file)
                    vim.fn.bufload(buf)
                    for _, lnum in ipairs(lnums) do
                        local line = vim.api.nvim_buf_get_lines(buf, lnum - 1, lnum, false)[1]
                        -- matched again on the buffer as it is now (it may differ from disk)
                        local ranges = line and find_all(line, query, exact) or {}
                        if #ranges > 0 then
                            vim.api.nvim_buf_set_lines(buf, lnum - 1, lnum, false,
                                { (replace_line(line, ranges, with)) })
                            done = done + #ranges
                        end
                    end
                    vim.api.nvim_buf_call(buf, function() vim.cmd("silent noautocmd write") end)
                end)
                if not ok then table.insert(failed, file .. ": " .. tostring(err)) end
            end
            vim.notify(("Replaced %d × %s → %s in %d files"):format(done, query, with, nfiles)
                .. (#failed > 0 and ("\nFailed:\n" .. table.concat(failed, "\n")) or ""),
                #failed > 0 and vim.log.levels.WARN or vim.log.levels.INFO, { title = "Replace" })
        end,
    })
end

function M.open_all()
    if vim.fn.executable("rg") == 0 then
        return vim.notify("Replace everywhere needs ripgrep (rg)", vim.log.levels.ERROR, { title = "Replace" })
    end
    Snacks.picker.grep({
        title = "Replace everywhere",
        layout = require("ui.settings").search_layout(),
        regex = false, -- literal, like r
        search = initial_query(),
        confirm = function(picker)
            local query = picker.input.filter.search
            picker:close()
            if query ~= "" then
                vim.schedule(function() replace_all_with(query) end)
            end
        end,
    })
end

-- F: search everywhere, literal like /
function M.search_all()
    Snacks.picker.grep({
        title = "Search everywhere",
        layout = require("ui.settings").search_layout(),
        regex = false,
    })
end

return M
