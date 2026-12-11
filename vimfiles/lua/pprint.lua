local pprint = {}

-- constants
local NEWLINE_THRESHOLD = 5
local IDENTIFIER_PATTERN = '^[%a_][%w_]*$'
local LUA_KEYWORDS = {}
for kw in ([[and break do else elseif end false for function goto if in local nil not or repeat return then true until while]]):gmatch('%a+') do
    LUA_KEYWORDS[kw] = true
end

-- helper functions
local function spaces(level, indent) return string.rep(' ', level * indent) end

local function is_identifier(str)
    return string.find(str, IDENTIFIER_PATTERN) ~= nil and not LUA_KEYWORDS[str]
end

-- escape backslashes, control characters and the quote character the literal is wrapped in
local function escape(s, quote)
    return (string.gsub(s, '[%c\\\'"]', function(c)
        if c == '\\' then return '\\\\'
        elseif c == '\n' then return '\\n'
        elseif c == '\r' then return '\\r'
        elseif c == '\t' then return '\\t'
        elseif c == quote then return '\\' .. c
        elseif c == '"' or c == '\'' then return c -- the other quote needs no escaping
        else return string.format('\\%03d', string.byte(c)) end
    end))
end

-- quote a string, preferring `preferred` unless it contains that quote and not the other one
local function quote_string(s, preferred)
    local other = preferred == '"' and '\'' or '"'
    local quote = preferred
    if string.find(s, preferred, 1, true) and not string.find(s, other, 1, true) then
        quote = other
    end
    return quote .. escape(s, quote) .. quote
end

local function display_key(key)
    if type(key) == 'string' then
        if is_identifier(key) then return key end
        return '[' .. quote_string(key, '"') .. ']'
    end
    return '[' .. tostring(key) .. ']'
end

local function is_array(table_)
    local i = 0
    for _ in pairs(table_) do
        i = i + 1
        if table_[i] == nil then return false end
    end
    return true
end

local function is_mixed(table_)
    if is_array(table_) then return false end
    local has_number_keys = false
    local has_other_keys = false
    for key, value in pairs(table_) do
        if type(key) == 'number' then
            has_number_keys = true
        else
            has_other_keys = true
        end
        if has_number_keys and has_other_keys then return true end
    end
    return false
end

local next = next

-- will choke on non-tables
local function isempty(table_) return next(table_) == nil end

-- formats a table; the caller handles cycle tracking
local function format_table(object, level, indent, seen)
    -- early return for empty table
    if isempty(object) then return '{}' end

    -- 3 cases we can have here:
    --   an array-like table (keys are numbers and 1-N)
    --   a dict-like table (keys are non-numbers)
    --   a mixed table (number and non-number keys)

    if is_array(object) then
        local highest_idx = 1
        for idx, _ in ipairs(object) do highest_idx = idx end
        local nl = highest_idx >= NEWLINE_THRESHOLD
        local s = '{'
        if nl then
            s = s .. '\n' .. spaces(level, indent)
        else
            s = s .. ' '
        end
        for idx, val in ipairs(object) do
            s = s .. pprint.pprint(val, level + 1, indent, seen)
            if idx == highest_idx then
                if nl then
                    s = s .. ',\n' .. spaces(level - 1, indent)
                else
                    s = s .. ' '
                end
            else
                s = s .. ','
                if nl then
                    s = s .. '\n' .. spaces(level, indent)
                else
                    s = s .. ' '
                end
            end
        end
        return s .. '}'
    end

    if is_mixed(object) then
        -- construct array part
        local highest_idx = 1
        for idx, _ in ipairs(object) do highest_idx = idx end
        local nl = highest_idx >= NEWLINE_THRESHOLD
        local s = '{\n' .. spaces(level, indent)
        for idx, val in ipairs(object) do
            s = s .. pprint.pprint(val, level + 1, indent, seen)
            if idx == highest_idx then
                s = s .. ';\n'
            else
                s = s .. ','
                if nl then
                    s = s .. '\n' .. spaces(level, indent)
                else
                    s = s .. ' '
                end
            end
        end

        -- construct dict part
        for key, value in pairs(object) do
            if not (type(key) == 'number' and key <= highest_idx and key >= 1) then
                s = s .. spaces(level, indent) .. display_key(key) .. ' = ' ..
                        pprint.pprint(value, level + 1, indent, seen) .. ',\n'
            end
        end
        return s .. spaces((level - 1), indent) .. '}'
    end

    local s = '{\n'
    for key, value in pairs(object) do
        s = s .. spaces(level, indent) .. display_key(key) .. ' = ' ..
                pprint.pprint(value, level + 1, indent, seen) .. ',\n'
    end
    return s .. spaces((level - 1), indent) .. '}'
end

function pprint.pprint(object, level, indent, seen)
    -- The last 3 arguments are optional, and are mainly used internally
    level = level or 1
    indent = indent or 2
    seen = seen or {}

    if type(object) ~= 'table' then
        if type(object) == 'string' then return quote_string(object, '\'') end
        return tostring(object)
    end

    -- only tables still being formatted count as cycles; shared references print in full
    if seen[object] then return '{...}' end
    seen[object] = true
    local s = format_table(object, level, indent, seen)
    seen[object] = nil
    return s
end

function pprint.print(object, level, indent, seen) print(pprint.pprint(object, level, indent, seen)) end

return pprint
