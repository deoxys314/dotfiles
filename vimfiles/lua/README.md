# Lua helpers

Small modules used from the Neovim config.

- `pprint.lua`: pretty-printer for tables
- `magic.lua`: lazy, chainable iterators with method syntax
- `marks.lua`: floating preview of marks with highlighting; `<CR>` jumps to
  a mark (Neovim only)

## pprint

```lua
local pprint = require('pprint')

pprint.pprint(value)  -- returns a string
pprint.print(value)   -- prints it
```

Output is mostly valid Lua that evaluates back to an equal value, barring
self-reference.

- Strings use single quotes, switching to double quotes when the string contains
  single quotes but not double quotes.
- Keys are written bare when they are identifiers (and not keywords), otherwise
  bracketed: `["my key"] = 1`.
- Arrays of 5 or more items go one per line.
- A table that refers to itself while being printed prints as `{...}`. Shared
  references (the same table in two places) print in full.

```lua
pprint.print({ 1, 2, x = 'a', ['my key'] = true })
-- {
--   1, 2;
--   ["my key"] = true,
--   x = 'a',
-- }
```

## magic

`magic` wraps an iterator so you can chain steps with
[UFCS](https://en.wikipedia.org/wiki/Uniform_function_call_syntax). An iterator
is any function that returns the next value, or `nil` when it's done. `false` is
a normal value, not the end.

```lua
local magic = require('magic')

magic(iter)                        -- wrap an iterator (also accepts ipairs/pairs results)
magic(ipairs(t))                   -- yields indices (1, 2, ...), not values; use magic.values(t) for values
magic(iter):map(f):filter(g)       -- steps are lazy; nothing runs until pulled
```

### Combinators

These return a new iterator and can be chained. Each one is also available as `magic.name(iter, ...)`.

| Call | Yields |
| --- | --- |
| `:map(f)` | `f(v)` for each value |
| `:filter(f)` | values where `f(v)` is truthy |
| `:chain(other)` | this iterator, then `other` |
| `:skip(n)` | everything after the first `n` values |
| `:skipwhile(f)` | everything from the first value where `f(v)` is false |
| `:takewhile(f)` | values until the first where `f(v)` is false |
| `:take(n)` | at most `n` values |
| `:terminate()` | stays at `nil` after the source first returns `nil` |

### Consumers

These take an iterator and return a value.

| Call | Returns |
| --- | --- |
| `:collect()` | array of all values |
| `:reduce(f)` or `:reduce(f, initial)` | folded value; `nil` for an empty source with no initial value |
| `:last()` | last value, or `nil` |

### Sources

These create an iterator from scratch. Use them directly (`magic.count(...)`); their results support method syntax.

| Call | Yields |
| --- | --- |
| `magic.count(start, step)` | `start`, `start + step`, ... (infinite) |
| `magic.cycle(array)` | the array's values, repeating (infinite) |
| `magic.range(start, stop, step)` | values from `start` to `stop` inclusive; step defaults to 1 |
| `magic.values(t)` | `t[1]`, `t[2]`, ... in order, until the first `nil` (like `ipairs`, without the index) |
| `magic.reiterate(x)` | `x`, forever |
| `magic.always_iterable(obj)` | a table's values, a string's characters, nothing for `nil`, or `obj` once for anything else |

### Example

Capitalize the first letter of each non-blank line in a file:

```lua
local magic = require('magic')

local lines = magic(io.lines('notes.txt'))
    :filter(function(l) return l ~= '' end)
    :map(function(l) return (l:gsub('^%l', string.upper)) end)
    :collect()
```

Wrap `gsub` in parentheses. It returns two values, and the parentheses keep only
the string.

### Notes

- Infinite sources (`count`, `cycle`, `reiterate`) need `:take(n)` or
  `:takewhile(f)` before `:collect()`, or they never finish.
- A `nil` returned from `:map(f)` ends the iteration, because `nil` is the end
  marker.
