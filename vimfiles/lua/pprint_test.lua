-- Run from the repo root with: lua vimfiles/lua/pprint_test.lua
local script_dir = debug.getinfo(1, 'S').source:match('^@(.*/)') or './'
package.path = script_dir .. '?.lua;' .. package.path
local pprint = require('pprint')

local failures = 0
local function check(name, cond, detail)
    if cond then
        print('ok    ' .. name)
    else
        failures = failures + 1
        print('FAIL  ' .. name .. (detail and ('\n      ' .. detail) or ''))
    end
end

local function deep_equal(a, b)
    if type(a) ~= type(b) then return false end
    if type(a) ~= 'table' then return a == b end
    for k, v in pairs(a) do
        if not deep_equal(v, b[k]) then return false end
    end
    for k in pairs(b) do
        if a[k] == nil then return false end
    end
    return true
end

-- output must be valid Lua that evaluates back to an equal value
local function round_trip(value)
    local text = pprint.pprint(value)
    local chunk, err = load('return ' .. text)
    if not chunk then return false, text .. '\n      load error: ' .. err end
    local ok, result = pcall(chunk)
    if not ok then return false, text .. '\n      run error: ' .. tostring(result) end
    return deep_equal(value, result), text
end

local round_trip_cases = {
    { name = 'empty table',                    value = {} },
    { name = 'array',                          value = { 1, 2, 3 } },
    { name = 'long array (newline threshold)', value = { 1, 2, 3, 4, 5, 6 } },
    { name = 'dict',                           value = { a = 1, b = 'two' } },
    { name = 'nested',                         value = { a = { b = { c = true } }, list = { { x = 1 }, { y = 2 } } } },
    { name = 'mixed',                          value = { 1, 2, x = 3 } },
    { name = 'keyword key',                    value = { ['end'] = 1 } },
    { name = 'key with space',                 value = { ['my key'] = 1 } },
    { name = 'boolean key',                    value = { [true] = 1 } },
    { name = 'negative and sparse number keys', value = { [-1] = 'a', [3] = 'b' } },
    { name = 'float key',                      value = { [1.5] = 'f' } },
    { name = 'identifier-like keys',           value = { foo1 = 1, _bar = 2 } },
    { name = 'single quote in string',         value = { "it's" } },
    { name = 'double quote in string',         value = { 'say "hi"' } },
    { name = 'both quotes in string',          value = { 'it\'s "x"' } },
    { name = 'both quotes in key',             value = { ['a\'b"c'] = 1 } },
    { name = 'backslash, newline, tab',        value = { 'a\\b\nc\td' } },
    { name = 'control characters',             value = { '\0\1\127' } },
}

for _, case in ipairs(round_trip_cases) do
    local ok, detail = round_trip(case.value)
    check('round trip: ' .. case.name, ok, not ok and detail or nil)
end

-- key formatting
local out = pprint.pprint({ ['my key'] = 1 })
check('space key is bracketed', out:find('["my key"] = 1', 1, true) ~= nil, out)

out = pprint.pprint({ ['end'] = 1 })
check('keyword key is bracketed', out:find('["end"] = 1', 1, true) ~= nil, out)

out = pprint.pprint({ [true] = 1 })
check('boolean key is bracketed', out:find('[true] = 1', 1, true) ~= nil, out)

-- shared references are printed in full, not as cycles
local shared = { 1 }
out = pprint.pprint({ a = shared, b = shared })
check('shared reference is not marked as cycle', not out:find('{...}', 1, true), out)

-- real cycles are marked and terminate
local dict_cycle = { x = 1 }
dict_cycle.self = dict_cycle
out = pprint.pprint(dict_cycle)
check('dict cycle is marked', out:find('self = {...}', 1, true) ~= nil, out)

local mixed_cycle = { 1, x = 1 }
mixed_cycle.self = mixed_cycle
local ok, result = pcall(pprint.pprint, mixed_cycle)
check('mixed cycle terminates', ok and result:find('{...}', 1, true) ~= nil,
    ok and result or tostring(result))

print(failures == 0 and '\nall tests passed' or ('\n' .. failures .. ' test(s) failed'))
os.exit(failures == 0 and 0 or 1)
