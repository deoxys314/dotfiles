-- Floating preview of marks, with highlighting. <CR> jumps to the mark under the cursor.
local M = {}

local ns = vim.api.nvim_create_namespace 'marks_float'

local function collect()
    local cur_buf = vim.api.nvim_get_current_buf()
    local cur_name = vim.api.nvim_buf_get_name(cur_buf)
    local seen, entries = {}, {}

    -- Global marks (A-Z, 0-9) come from getmarklist(); buffer-local ones from getmarklist(buf).
    local sources = { vim.fn.getmarklist(), vim.fn.getmarklist(cur_buf) }
    for _, list in ipairs(sources) do
        for _, item in ipairs(list) do
            local name = item.mark:sub(2) -- strip the leading quote
            local bufnr, lnum, col = item.pos[1], item.pos[2], item.pos[3]
            if not seen[name] and lnum > 0 then
                seen[name] = true
                local file = item.file or (bufnr == cur_buf and cur_name) or
                                 vim.api.nvim_buf_get_name(bufnr)
                local same_file = vim.fn.fnamemodify(file, ':p') ==
                                      vim.fn.fnamemodify(cur_name, ':p')
                table.insert(entries, {
                    name = name,
                    lnum = lnum,
                    col = col,
                    file = not same_file and file or nil,
                    text = vim.trim(vim.fn.getbufline(bufnr, lnum)[1] or ''),
                })
            end
        end
    end

    -- Sort: a-z, A-Z, 0-9, then special marks.
    local function rank(name)
        if name:match '^%l$' then return 1 end
        if name:match '^%u$' then return 2 end
        if name:match '^%d$' then return 3 end
        return 4
    end
    table.sort(entries, function(a, b)
        local ra, rb = rank(a.name), rank(b.name)
        if ra ~= rb then return ra < rb end
        return a.name < b.name
    end)
    return entries
end

local function open_window(lines, title)
    local buf = vim.api.nvim_create_buf(false, true)
    vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
    vim.bo[buf].modifiable = false
    vim.bo[buf].bufhidden = 'wipe'
    vim.bo[buf].buftype = 'nofile'

    local longest = 0
    for _, line in ipairs(lines) do longest = math.max(longest, vim.fn.strdisplaywidth(line)) end
    local width = math.min(vim.o.columns - 4, math.max(40, longest + 2))
    local height = math.min(vim.o.lines - 6, #lines)

    local win = vim.api.nvim_open_win(buf, true, {
        relative = 'editor',
        width = width,
        height = height,
        row = math.floor((vim.o.lines - height) / 2),
        col = math.floor((vim.o.columns - width) / 2),
        style = 'minimal',
        border = 'single',
        title = title,
        title_pos = 'center',
    })
    vim.wo[win].wrap = false
    vim.wo[win].cursorline = true

    for _, lhs in ipairs { 'q', '<Esc>' } do
        vim.keymap.set('n', lhs, '<cmd>close<cr>',
                       { buffer = buf, nowait = true, desc = 'Close marks window.' })
    end
    return buf, win
end

-- Show marks in a floating window; <CR> jumps to the mark under the cursor.
function M.show()
    local entries = collect()
    if #entries == 0 then
        vim.notify('No marks set', vim.log.levels.INFO)
        return
    end

    local lines, hls = {}, {}
    for i, e in ipairs(entries) do
        local mark = string.format(' %s ', e.name)
        local pos = string.format('%5d:%-4d', e.lnum, e.col)
        local file = e.file and (vim.fn.fnamemodify(e.file, ':~:.') .. '  ') or ''
        local line = mark .. ' ' .. pos .. '  ' .. file .. e.text
        lines[i] = line
        table.insert(hls, { i - 1, 0, #mark, 'Identifier' })
        table.insert(hls, { i - 1, #mark + 1, #mark + 1 + #pos, 'Number' })
        if e.file then
            local start = #mark + 1 + #pos + 2
            table.insert(hls, { i - 1, start, start + #file, 'Directory' })
        end
        if e.text ~= '' then table.insert(hls, { i - 1, #line - #e.text, #line, 'Comment' }) end
    end

    local buf, win = open_window(lines, ' :marks ')
    for _, hl in ipairs(hls) do
        vim.api.nvim_buf_set_extmark(buf, ns, hl[1], hl[2], { end_col = hl[3], hl_group = hl[4] })
    end

    local function jump(entry)
        vim.api.nvim_win_close(win, true)
        local ok, err = pcall(vim.cmd, 'normal! `' .. entry.name)
        if not ok then vim.notify(err, vim.log.levels.ERROR) end
    end

    vim.keymap.set('n', '<CR>', function()
        local entry = entries[vim.api.nvim_win_get_cursor(win)[1]]
        if entry then jump(entry) end
    end, { buffer = buf, nowait = true, desc = 'Jump to mark.' })
end

return M
