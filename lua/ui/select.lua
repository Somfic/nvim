-- A snacks picker over a fixed list that previews each item as the cursor moves
-- onto it: <CR> keeps it, <Esc> puts back what was there. Used by the UI pickers
-- (font, statusline, scrollbar).
--
-- opts.title    picker title
-- opts.items    { { text = ..., desc? = ..., <anything else> } }
-- opts.current  text of the item in effect now; listed first, so opening the
--               picker changes nothing
-- opts.preview  fun(item) applies an item
-- opts.confirm? fun(item) after <CR> (the item is already applied)
-- opts.cancel   fun() restores the state from before the picker opened
-- opts.delay?   ms to wait before previewing, for slow previews (default 0)
return function(opts)
    local items = {}
    for _, item in ipairs(opts.items) do
        if item.text == opts.current then
            table.insert(items, 1, item)
        else
            table.insert(items, item)
        end
    end

    local timer = assert(vim.uv.new_timer())
    local shown, chosen = items[1], false
    Snacks.picker.pick({
        title = opts.title,
        items = items,
        preview = "none",
        layout = { preset = "select" },
        format = function(item)
            local line = { { item.text, "SnacksPickerLabel" } }
            if item.desc then table.insert(line, { "  " .. item.desc, "Comment" }) end
            return line
        end,
        on_change = function(_, item)
            if not item or item == shown then return end
            timer:start(opts.delay or 0, 0, vim.schedule_wrap(function()
                shown = item
                opts.preview(item)
            end))
        end,
        confirm = function(picker, item)
            chosen = true
            timer:stop()
            picker:close()
            if not item then return end
            if item ~= shown then opts.preview(item) end
            if opts.confirm then opts.confirm(item) end
        end,
        on_close = function()
            timer:stop()
            timer:close()
            if not chosen and shown ~= items[1] then opts.cancel() end
        end,
    })
end
