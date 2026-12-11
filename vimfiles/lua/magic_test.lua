-- Run from the repo root with: lua vimfiles/lua/magic_test.lua
-- (or: ./scripts/nlua vimfiles/lua/magic_test.lua to use Neovim's Lua)
local script_dir = debug.getinfo(1, 'S').source:match('^@(.*/)') or './'
package.path = script_dir .. '?.lua;' .. package.path
local magic = require('magic')

local failures = 0
local function check(name, cond, detail)
    if cond then
        print('ok    ' .. name)
    else
        failures = failures + 1
        print('FAIL  ' .. name .. (detail and ('\n      ' .. detail) or ''))
    end
end

local function show(value)
    if type(value) ~= 'table' then return tostring(value) end
    local parts = {}
    for i = 1, #value do parts[i] = tostring(value[i]) end
    return '{' .. table.concat(parts, ', ') .. '}'
end

-- Element-wise equality for arrays; `false` is a real value here.
local function same_list(a, b)
    if type(a) ~= 'table' or type(b) ~= 'table' or #a ~= #b then return false end
    for i = 1, #a do if a[i] ~= b[i] then return false end end
    return true
end

-- Drains an iterator by calling it directly (not via generic for).
local function drain(it, limit)
    local out = {}
    local v = it()
    while v ~= nil and (limit == nil or #out < limit) do
        out[#out + 1] = v
        v = it()
    end
    return out
end

local function src(t)
    local i = 0
    return function()
        i = i + 1
        return t[i]
    end
end

local function identity(x) return x end
local function double(x) return x * 2 end
local function is_even(x) return x % 2 == 0 end
local function greater_than_two(x) return x > 2 end
local function add(a, b) return a + b end

-- Calls `fn` and returns pcall's (ok, result).
local function no_error(fn) return pcall(fn) end

-- construction and tostring

check('magic() tostring', tostring(magic(src { 1 })) == 'Magic[function]',
      tostring(magic(src { 1 })))

check('map tostring nests argument names',
      tostring(magic(src { 1 }):map(double)) == 'Map[Magic[function],function]',
      tostring(magic(src { 1 }):map(double)))

check('chain tostring',
      tostring(magic(src { 1 }):chain(src { 2 })) == 'Chain[Magic[function],function]',
      tostring(magic(src { 1 }):chain(src { 2 })))

check('range tostring with default step', tostring(magic.range(0, 3)) == 'Range[0,3,1]',
      tostring(magic.range(0, 3)))

check('range tostring with float step', tostring(magic.range(0, 1, 0.5)) == 'Range[0,1,0.5]',
      tostring(magic.range(0, 1, 0.5)))

check('reiterate tostring', tostring(magic.reiterate('x')) == 'Reiterate[x]',
      tostring(magic.reiterate('x')))

local constructors = {
    { 'chain', function() return magic(src { 1 }):chain(src { 2 }) end },
    { 'map', function() return magic(src { 1 }):map(double) end },
    { 'filter', function() return magic(src { 1 }):filter(is_even) end },
    { 'skip', function() return magic(src { 1 }):skip(1) end },
    { 'skipwhile', function() return magic(src { 1 }):skipwhile(is_even) end },
    { 'takewhile', function() return magic(src { 1 }):takewhile(is_even) end },
    { 'take', function() return magic(src { 1 }):take(1) end },
    { 'terminate', function() return magic(src { 1 }):terminate() end },
    { 'range', function() return magic.range(0, 2) end },
    { 'reiterate', function() return magic.reiterate(1) end },
    { 'count', function() return magic.count(0) end },
    { 'cycle', function() return magic.cycle({ 1 }) end },
    { 'always_iterable', function() return magic.always_iterable({ 1 }) end },
}
for _, c in ipairs(constructors) do
    local ok, obj = no_error(c[2])
    local text_ok, text = no_error(function() return tostring(obj) end)
    check('constructs and tostrings: ' .. c[1], ok and text_ok and not text:find('0x', 1, true),
          tostring(text))
end

-- magic(iter, state, control) follows the generic-for protocol

check('magic() wraps ipairs with state', same_list(drain(magic(ipairs({ 'a', 'b' }))), { 1, 2 }),
      show(drain(magic(ipairs({ 'a', 'b' })))))

check('magic() wraps empty ipairs', same_list(drain(magic(ipairs({}))), {}))

check('magic() wraps pairs (keys of array)', same_list(drain(magic(pairs({ 10 }))), { 1 }))

check('magic object works in generic for', (function()
    local seen = {}
    for v in magic(src { 1, 2 }) do seen[#seen + 1] = v end
    return same_list(seen, { 1, 2 })
end)())

-- falsy values are data, not end-of-stream

check('map keeps false values',
      same_list(drain(magic(src { 1, false, 3 }):map(identity)), { 1, false, 3 }),
      show(drain(magic(src { 1, false, 3 }):map(identity))))

check('filter keeps false values',
      same_list(drain(magic(src { false, 1 }):filter(function() return true end)), { false, 1 }))

check('chain keeps false values',
      same_list(drain(magic(src { false }):chain(src { false })), { false, false }))

check('takewhile keeps false values', same_list(
          drain(magic(src { false, 1 }):takewhile(function() return true end)), { false, 1 }))

check('collect keeps false values', same_list(magic.collect(src { false, true }), { false, true }))

check('last returns false', magic.last(src { 1, false }) == false)

check('reduce with false initial uses it',
      magic.reduce(src { true, true }, function(a, b) return tostring(a) .. tostring(b) end, false) ==
          'falsetruetrue')

check('reduce without initial uses false as first element',
      magic.reduce(src { false, true }, function(a, b) return tostring(a) .. '|' .. tostring(b) end) ==
          'false|true')

-- map and filter

check('map applies function', same_list(drain(magic(src { 1, 2, 3 }):map(double)), { 2, 4, 6 }))

check('map stops at source end', same_list(drain(magic(src { 1 }):map(double)), { 2 }))

check('filter keeps matches', same_list(drain(magic(src { 1, 2, 3, 4 }):filter(is_even)), { 2, 4 }))

check('filter with no matches is empty', same_list(drain(magic(src { 1, 3 }):filter(is_even)), {}))

-- chain

check('chain concatenates', same_list(drain(magic(src { 1, 2 }):chain(src { 3 })), { 1, 2, 3 }))

check('chain with empty first', same_list(drain(magic(src {}):chain(src { 3 })), { 3 }))

check('chain with empty second', same_list(drain(magic(src { 1 }):chain(src {})), { 1 }))

check('chain with both empty', same_list(drain(magic(src {}):chain(src {})), {}))

check('chain of magic objects',
      same_list(drain(magic(src { 1 }):chain(magic(src { 2 }):map(double))), { 1, 4 }))

-- skip

check('skip 0 yields everything', same_list(drain(magic(src { 1, 2, 3 }):skip(0)), { 1, 2, 3 }))

check('skip n drops first n', same_list(drain(magic(src { 1, 2, 3 }):skip(2)), { 3 }))

check('skip past end is empty without error', (function()
    local ok, result = no_error(function() return drain(magic(src { 1 }):skip(5)) end)
    return ok and same_list(result, {})
end)())

-- skipwhile

check('skipwhile drops leading matches', same_list(
          drain(magic(src { 1, 2, 5, 1 }):skipwhile(function(x) return x < 3 end)), { 5, 1 }))

check('skipwhile with nothing matching',
      same_list(drain(magic(src { 5, 1 }):skipwhile(function(x) return x < 3 end)), { 5, 1 }))

check('skipwhile when everything matches is empty without error', (function()
    local ok, result = no_error(function()
        return drain(magic(src { 1, 1 }):skipwhile(function(x) return x < 3 end))
    end)
    return ok and same_list(result, {})
end)())

check('skipwhile on empty source is empty', (function()
    local ok, result = no_error(function()
        return drain(magic(src {}):skipwhile(function(x) return x < 3 end))
    end)
    return ok and same_list(result, {})
end)())

-- takewhile

check('takewhile stops at first failure', same_list(
          drain(magic(src { 1, 2, 5, 1 }):takewhile(function(x) return x < 3 end)), { 1, 2 }))

check('takewhile with all matching does not error at end of source', (function()
    local ok, result = no_error(function()
        return drain(magic(src { 1, 2 }):takewhile(function(x) return x < 3 end))
    end)
    return ok and same_list(result, { 1, 2 })
end)())

check('takewhile on empty source is empty', (function()
    local ok, result = no_error(function()
        return drain(magic(src {}):takewhile(function(x) return x < 3 end))
    end)
    return ok and same_list(result, {})
end)())

check('takewhile does not call predicate after failure', (function()
    local calls = 0
    drain(magic(src { 1, 5, 1 }):takewhile(function(x)
        calls = calls + 1
        return x < 3
    end))
    return calls == 2
end)(), 'predicate calls: expected 2')

-- take

check('take yields first n', same_list(drain(magic(src { 1, 2, 3, 4 }):take(2)), { 1, 2 }))

check('take more than source yields all', same_list(drain(magic(src { 1, 2 }):take(5)), { 1, 2 }))

check('take 0 is empty', same_list(drain(magic(src { 1, 2 }):take(0)), {}))

-- terminate

check('terminate passes values through',
      same_list(drain(magic(src { 1, 2 }):terminate()), { 1, 2 }))

check('terminate stays exhausted after first nil', (function()
    local vals = { [1] = 1, [3] = 2 }
    local i = 0
    local it = magic(function()
        i = i + 1
        return vals[i]
    end):terminate()
    local first, second, third = it(), it(), it()
    return first == 1 and second == nil and third == nil
end)())

-- sources

check('count defaults to 0, step 1', same_list(drain(magic.count(), 3), { 0, 1, 2 }))

check('count with start and step', same_list(drain(magic.count(5, 2), 3), { 5, 7, 9 }))

check('count with negative step', same_list(drain(magic.count(0, -1), 3), { 0, -1, -2 }))

check('count with fractional step', same_list(drain(magic.count(0, 0.5), 3), { 0, 0.5, 1 }))

check('count supports method syntax', same_list(magic.count(1):take(3):collect(), { 1, 2, 3 }))

check('cycle repeats array', same_list(drain(magic.cycle({ 1, 2 }), 5), { 1, 2, 1, 2, 1 }))

check('cycle of single element', same_list(drain(magic.cycle({ 1 }), 3), { 1, 1, 1 }))

check('cycle of empty table errors', (function()
    local result, err = magic.cycle({})
    return result == nil and err == 'Table must have a value at position 1!'
end)())

check('cycle of non-table errors', (function()
    local result, err = magic.cycle(5)
    return result == nil and err == 'Must be a table!'
end)())

-- range

check('range inclusive of stop', same_list(drain(magic.range(0, 3)), { 0, 1, 2, 3 }))

check('range with negative step', same_list(drain(magic.range(3, 0, -1)), { 3, 2, 1, 0 }))

check('range with start above stop and default step is empty',
      same_list(drain(magic.range(5, 1)), {}))

check('range with single point', same_list(drain(magic.range(0, 0)), { 0 }))

check('range with step larger than span', same_list(drain(magic.range(0, 10, 3)), { 0, 3, 6, 9 }))

check('range with fractional step',
      same_list(drain(magic.range(0, 1, 0.25)), { 0, 0.25, 0.5, 0.75, 1 }))

check('range fractional steps do not accumulate error', (function()
    local values = drain(magic.range(0, 1, 0.1))
    return #values == 11 and math.abs(values[11] - 1) < 1e-9
end)())

check('range with zero step errors', (function()
    local result, err = magic.range(0, 1, 0)
    return result == nil and err == 'Step must not be zero!'
end)())

check('range without stop errors', (function()
    local result, err = magic.range(0, nil)
    return result == nil and err == 'Must provide both start and stop values!'
end)())

check('reiterate repeats element', same_list(drain(magic.reiterate('x'), 3), { 'x', 'x', 'x' }))

-- always_iterable

check('always_iterable yields table values', (function()
    local values = drain(magic.always_iterable({ 10, 20, 30 }))
    table.sort(values)
    return same_list(values, { 10, 20, 30 })
end)())

check('always_iterable of empty table', same_list(drain(magic.always_iterable({})), {}))

check('always_iterable of table with false value',
      same_list(drain(magic.always_iterable({ false })), { false }))

check('always_iterable table stays exhausted', (function()
    local it = magic.always_iterable({ 1 })
    local _ = it()
    return it() == nil and it() == nil
end)())

check('always_iterable yields string characters',
      same_list(drain(magic.always_iterable('abc')), { 'a', 'b', 'c' }))

check('always_iterable of empty string', same_list(drain(magic.always_iterable('')), {}))

check('always_iterable of non-iterable yields itself',
      same_list(drain(magic.always_iterable(5)), { 5 }))

check('always_iterable of false yields false',
      same_list(drain(magic.always_iterable(false)), { false }))

check('always_iterable of nil is empty', same_list(drain(magic.always_iterable(nil)), {}))

-- consumers

check('collect gathers values', same_list(magic.collect(src { 1, 2, 3 }), { 1, 2, 3 }))

check('collect of empty source', same_list(magic.collect(src {}), {}))

check('reduce without initial', magic.reduce(src { 1, 2, 3 }, add) == 6)

check('reduce with initial', magic.reduce(src { 1, 2, 3 }, add, 10) == 16)

check('reduce of empty source without initial is nil', magic.reduce(src {}, add) == nil)

check('reduce without function errors', (function()
    local result, err = magic.reduce(src { 1 })
    return result == nil and err == 'No reduction function provided!'
end)())

check('last of values', magic.last(src { 1, 2, 3 }) == 3)

check('last of empty source is nil', magic.last(src {}) == nil)

-- method syntax

check('method chain: map, filter, collect',
      same_list(magic(src { 1, 2, 3 }):map(double):filter(greater_than_two):collect(), { 4, 6 }))

check('method syntax: skip then last', magic(src { 1, 2, 3 }):skip(1):last() == 3)

check('method syntax: reduce', magic(src { 1, 2, 3 }):reduce(add) == 6)

check('method syntax: chain then collect',
      same_list(magic(src { 1, 2 }):chain(src { 3 }):collect(), { 1, 2, 3 }))

check('method syntax: take then collect',
      same_list(magic(src { 1, 2, 3 }):take(2):collect(), { 1, 2 }))

-- laziness

check('map does not call function until pulled', (function()
    local calls = 0
    local it = magic(src { 1, 2, 3 }):map(function(x)
        calls = calls + 1
        return x
    end)
    local before = calls
    it()
    return before == 0 and calls == 1
end)())

print(failures == 0 and '\nall tests passed' or ('\n' .. failures .. ' test(s) failed'))
os.exit(failures == 0 and 0 or 1)
