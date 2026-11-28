-- Tab slide: switching buffers with <Tab>/<S-Tab> slides the old content out and
-- the new content in, sideways. Set by the "Tab slide" UI setting.
--
-- A window can't be drawn half-moved, so it's faked: the switch happens at once,
-- then two floats cover the window's text area (its sign/number column stays, and
-- so do the minimap or scrollbar on its right edge):
-- one showing the old buffer, one the new, at their own scroll positions. Each
-- frame they're resized and scrolled sideways ('leftcol') so the old one leaves
-- and the new one enters; then they close, uncovering the real window.
local M = {}

M.enabled = true
M.duration = 180 -- ms

local active -- the running slide, so a quick second <Tab> can finish it first

local function stop()
    if not active then return end
    active.timer:stop()
    active.timer:close()
    for _, win in pairs(active.wins) do
        if vim.api.nvim_win_is_valid(win) then vim.api.nvim_win_close(win, true) end
    end
    active = nil
end

-- Leftmost screen column of the floats attached to `win` (the minimap, the
-- scrollbar), or nil
local function attached_edge(win)
    local edge
    for _, w in ipairs(vim.api.nvim_list_wins()) do
        local cfg = vim.api.nvim_win_get_config(w)
        if cfg.relative == "win" and cfg.win == win then
            -- from its config: its screen position isn't always up to date
            local col = vim.fn.getwininfo(win)[1].wincol - 1 + math.floor(cfg.col)
            if (cfg.anchor or "NW"):sub(2) == "E" then col = col - cfg.width end
            edge = math.min(edge or col, col)
        end
    end
    return edge
end

-- A float over the text area showing `buf` from `topline`, or nil if 0 wide
local function cover(area, buf, topline, col, width, leftcol)
    if width < 1 then return nil end
    local win = vim.api.nvim_open_win(buf, false, {
        relative = "editor",
        row = area.row,
        col = col,
        width = width,
        height = area.height,
        style = "minimal",
        -- not 'winborder' (the Borders setting): a border would also make it 2 rows
        -- taller than the window, and nvim moves floats that don't fit upward
        border = "none",
        focusable = false,
        zindex = 40,
        noautocmd = true,
    })
    vim.wo[win].winhighlight = "NormalFloat:Normal"
    vim.wo[win].wrap = false
    vim.api.nvim_win_call(win, function()
        vim.fn.winrestview({ topline = topline, leftcol = leftcol })
    end)
    return win
end

local function place(win, area, col, width, leftcol)
    vim.api.nvim_win_set_config(win, {
        relative = "editor",
        row = area.row,
        col = col,
        width = width,
        height = area.height,
    })
    vim.api.nvim_win_call(win, function() vim.fn.winrestview({ leftcol = leftcol }) end)
end

-- Run `switch` (which changes the current window's buffer), animated.
-- direction 1: content moves left (next); -1: moves right (previous).
function M.switch(direction, switch)
    stop()
    local win = vim.api.nvim_get_current_win()
    local old_buf, old_top = vim.api.nvim_win_get_buf(win), vim.fn.line("w0")
    local edge = attached_edge(win)
    switch()
    local new_buf = vim.api.nvim_win_get_buf(win)
    if not M.enabled or new_buf == old_buf or vim.api.nvim_get_current_win() ~= win
        or vim.api.nvim_win_get_config(win).relative ~= "" then
        return
    end
    local new_top = vim.fn.line("w0")

    local info = vim.fn.getwininfo(win)[1]
    local area = {
        row = info.winrow - 1,
        col = info.wincol - 1 + info.textoff,
        width = info.width - info.textoff,
        height = info.height,
    }
    -- stop short of the minimap/scrollbar, so they stay put while the text slides
    edge = math.min(edge or math.huge, attached_edge(win) or math.huge)
    if edge < area.col + area.width then area.width = edge - area.col end
    if area.width < 2 then return end
    local W = area.width

    -- x: how far the content has moved, 0 .. W
    local function frame(x)
        local old_col, old_width, old_left, new_col, new_width, new_left
        if direction > 0 then -- old leaves left, new enters from the right
            old_col, old_width, old_left = area.col, W - x, x
            new_col, new_width, new_left = area.col + W - x, x, 0
        else -- old leaves right, new enters from the left
            old_col, old_width, old_left = area.col + x, W - x, 0
            new_col, new_width, new_left = area.col, x, W - x
        end
        for name, spec in pairs({
            old = { old_buf, old_top, old_col, old_width, old_left },
            new = { new_buf, new_top, new_col, new_width, new_left },
        }) do
            local w = active.wins[name]
            if spec[4] < 1 then
                if w and vim.api.nvim_win_is_valid(w) then vim.api.nvim_win_close(w, true) end
                active.wins[name] = nil
            elseif w and vim.api.nvim_win_is_valid(w) then
                place(w, area, spec[3], spec[4], spec[5])
            else
                active.wins[name] = cover(area, spec[1], spec[2], spec[3], spec[4], spec[5])
            end
        end
    end

    active = { timer = assert(vim.uv.new_timer()), wins = {} }
    local start = vim.uv.hrtime()
    local ok = pcall(frame, 0)
    if not ok then return stop() end
    active.timer:start(0, 8, vim.schedule_wrap(function()
        if not active then return end
        local t = math.min((vim.uv.hrtime() - start) / 1e6 / M.duration, 1)
        local eased = 1 - (1 - t) ^ 3 -- ease out
        if t >= 1 or not pcall(frame, math.floor(W * eased + 0.5)) then
            return stop()
        end
    end))
end

return M
