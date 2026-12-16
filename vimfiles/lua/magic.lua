local tinsert = table.insert
local concat = table.concat
local BRACES = { '[', ']' }

local magic = {}

-- Method table used by `obj:method(...)`. Filled in at the bottom of the file.
local methods = {}

-- "table: 0x55d0..." -> "table", "function: 0x55d0..." -> "function"
local function describe_arg(obj) return (string.gsub(tostring(obj), ':%s*0x%x+$', '', 1)) end

local function describe(name, args, n)
    local parts = {}
    for i = 1, n do parts[i] = describe_arg(args[i]) end
    return name .. BRACES[1] .. concat(parts, ',') .. BRACES[2]
end

-- Builds a callable iterator object. `call` is the iterator function, `name` and
-- `...` are used for __tostring.
local function make_iter(call, name, ...)
    local args, n = { ... }, select('#', ...)
    return setmetatable({}, {
        __call = call,
        __index = methods,
        __tostring = function() return describe(name, args, n) end,
    })
end

-- magic(iter, state, control) wraps a generic-for style iterator, so
-- magic(ipairs(t)) and magic(pairs(t)) work. Only the first returned value of
-- each step is yielded, which is the key or index for ipairs/pairs. Use
-- magic.values(t) to get the values instead.
setmetatable(magic, {
    __call = function(_, iter, state, control)
        local ctrl = control
        return make_iter(function()
            local value = iter(state, ctrl)
            ctrl = value
            return value
        end, 'Magic', iter)
    end,
})

-- combinators: take an iterator and return a new one

function magic.chain(iter, other)
    local first_done = false
    return make_iter(function()
        if not first_done then
            local val = iter()
            if val ~= nil then return val end
            first_done = true
        end
        return other()
    end, 'Chain', iter, other)
end

function magic.map(iter, f)
    return make_iter(function()
        local val = iter()
        if val == nil then return nil end
        return f(val)
    end, 'Map', iter, f)
end

function magic.filter(iter, f)
    return make_iter(function()
        local val = iter()
        while val ~= nil do
            if f(val) then return val end
            val = iter()
        end
        return nil
    end, 'Filter', iter, f)
end

function magic.skip(iter, n)
    local skipped = false
    return make_iter(function()
        if not skipped then
            skipped = true
            for _ = 1, n do if iter() == nil then return nil end end
        end
        return iter()
    end, 'Skip', iter, n)
end

-- skips until the first value for which f is false
function magic.skipwhile(iter, f)
    local done_skipping = false
    return make_iter(function()
        if done_skipping then return iter() end
        local val = iter()
        while val ~= nil and f(val) do val = iter() end
        done_skipping = true
        return val
    end, 'SkipWhile', iter, f)
end

function magic.takewhile(iter, f)
    local done = false
    return make_iter(function()
        if done then return nil end
        local val = iter()
        if val ~= nil and f(val) then return val end
        done = true
        return nil
    end, 'TakeWhile', iter, f)
end

-- yields at most n values
function magic.take(iter, n)
    local taken, done = 0, false
    return make_iter(function()
        if done or taken >= n then return nil end
        taken = taken + 1
        local val = iter()
        if val == nil then done = true end
        return val
    end, 'Take', iter, n)
end

function magic.terminate(iter)
    local has_returned_nil = false
    return make_iter(function()
        if has_returned_nil then return nil end
        local val = iter()
        if val == nil then has_returned_nil = true end
        return val
    end, 'Terminate', iter)
end

-- consumers: take an iterator and return a plain value

function magic.collect(iter)
    local t = {}
    local val = iter()
    while val ~= nil do
        tinsert(t, val)
        val = iter()
    end
    return t
end

function magic.collect_set(iter)
    local t = {}
    local val = iter()
    while val ~= nil do
        t[val] = true
        val = iter()
    end
    return t
end

-- reduce(iter, f) or reduce(iter, f, initial); a `false` or `nil` initial
-- value counts as given when it is passed explicitly.
function magic.reduce(iter, f, ...)
    if f == nil then return nil, 'No reduction function provided!' end
    local value
    if select('#', ...) > 0 then
        value = ...
    else
        value = iter()
        if value == nil then return nil end
    end
    local element = iter()
    while element ~= nil do
        value = f(value, element)
        element = iter()
    end
    return value
end

function magic.last(iter)
    local previous, value = nil, iter()
    while value ~= nil do
        previous = value
        value = iter()
    end
    return previous
end

-- sources: create a new iterator from scratch

-- tables yield their values (in pairs order), strings yield characters,
-- nil yields nothing, and any other value yields itself once.
function magic.always_iterable(obj)
    local obj_type = type(obj)
    if obj_type == 'table' then
        local key, done = nil, false
        return make_iter(function()
            if done then return nil end
            local value
            key, value = next(obj, key)
            if key == nil then done = true end
            return value
        end, 'Iterable', obj)
    elseif obj_type == 'string' then
        return make_iter(string.gmatch(obj, '.'), 'Iterable', obj)
    else
        local emitted = false
        return make_iter(function()
            if emitted then return nil end
            emitted = true
            return obj
        end, 'Iterable', obj)
    end
end

-- yields t[1], t[2], ... in order until the first nil (like ipairs, without
-- the index)
function magic.values(t)
    local i = 0
    return make_iter(function()
        i = i + 1
        return t[i]
    end, 'Values', t)
end

-- yields start, start + step, ... (infinite)
function magic.count(start, step)
    local current = start or 0
    local stepsize = step or 1
    local started = false
    return make_iter(function()
        if started then current = current + stepsize end
        started = true
        return current
    end, 'Count', start or 0, step or 1)
end

function magic.cycle(array)
    if type(array) ~= 'table' then return nil, 'Must be a table!' end
    if array[1] == nil then return nil, 'Table must have a value at position 1!' end
    local max = #array
    local idx = 0
    return make_iter(function()
        if idx >= max then idx = 0 end
        idx = idx + 1
        return array[idx]
    end, 'Cycle', array)
end

-- inclusive of stop; works for negative and fractional steps
function magic.range(start, stop, step)
    if start == nil or stop == nil then return nil, 'Must provide both start and stop values!' end
    local mystep = step or 1
    if mystep == 0 then return nil, 'Step must not be zero!' end
    local index, done = 0, false
    return make_iter(function()
        if done then return nil end
        -- computed from index so fractional steps don't accumulate error
        local current = start + index * mystep
        if (mystep > 0 and current > stop) or (mystep < 0 and current < stop) then
            done = true
            return nil
        end
        index = index + 1
        return current
    end, 'Range', start, stop, mystep)
end

function magic.reiterate(element)
    return make_iter(function() return element end, 'Reiterate', element)
end

-- Methods for `obj:name(...)`: the combinators and the consumers, which all take
-- an iterator as their first argument. Sources such as `count` are not methods.
for _, name in ipairs({
    'chain',
    'map',
    'filter',
    'skip',
    'skipwhile',
    'takewhile',
    'take',
    'terminate',
    'collect',
    'collect_set',
    'reduce',
    'last',
}) do methods[name] = magic[name] end

return magic
