-- module: todo.luau dates.luau storage.luau
-- Middle click: the clipboard text becomes a task. Panel closed: the widget
-- writes todo.json. Panel open: it hands the text to the panel, which owns the
-- file then.
local loaded = {}
function require(path)
    local name = path:match("([%w_]+%.luau)$")
    loaded[name] = loaded[name] or loadstring(MODULES[name])()
    return loaded[name]
end

local exists, content, decoded, written, clip = true, "stub", nil, nil, nil
local store, watchers, notes, errors = {}, {}, {}, {}
barWidget = { setGlyph = function() end, setGlyphColor = function() end, setText = function() end, setTooltip = function() end }
noctalia = {
    getConfig = function() return nil end,
    expandPath = function(p) return p end,
    tr = function(key) return key end,
    string = { trim = function(v) return (v:match("^%s*(.-)%s*$")) end },
    clipboardText = function() return clip end,
    fileExists = function() return exists end,
    mkdirAll = function() return true end,
    readFile = function() return content end,
    readFileAsync = function(_, cb) cb("stub"); return true end,
    writeFile = function(_, data) written = data; return true end,
    json = { decode = function() return decoded end, encode = function(t) return t end },
    notify = function(_, body) table.insert(notes, body) end,
    notifyError = function(_, body) table.insert(errors, body) end,
    nowMs = function() return 42 end,
    state = {
        watch = function(k, cb) watchers[k] = cb end,
        get = function(k) return store[k] end,
        set = function(k, v) store[k] = v end,
    },
    setUpdateInterval = function() end,
    sound = { load = function() end, play = function() end },
}
loadstring(MODULES["todo.luau"])()

local function reset(tasks)
    decoded = { version = 2, sort = "manual", hideCompleted = true, showCount = false, tasks = tasks }
    exists, content, written = true, "stub", nil
end

reset({ { id = 4, text = "old", priority = "low", done = false } })
clip = "  buy\n\tmilk  "
onMiddleClick()
assert(written.tasks[1].text == "buy milk", "one clean line at the top")
assert(written.tasks[1].id == 5 and written.tasks[1].priority == "medium" and written.tasks[1].done == false)
assert(written.tasks[2].text == "old", "old task kept")
assert(written.sort == "manual" and written.hideCompleted == true and written.showCount == false, "options kept")
assert(notes[1] == "buy milk", "says what it added")

reset({})
clip = string.rep("è", 600)
onMiddleClick()
assert(utf8.len(written.tasks[1].text) == 500, "capped on a character boundary")

reset({})
clip = "x" .. string.rep("è", 100000)
onMiddleClick()
assert(utf8.len(written.tasks[1].text) == 500, "huge clipboard, cut between characters")

for _, bad in ipairs({ "", "  \n ", "\255\254" }) do
    reset({})
    clip = bad
    onMiddleClick()
    assert(written == nil, "nothing to add")
end
clip = nil
onMiddleClick()
assert(written == nil and errors[1] == "clipboard_empty")

-- never overwrite a file that cannot be read back
clip = "x"
reset({})
decoded = nil
onMiddleClick()
assert(written == nil and errors[#errors] == "quick_add_failed", "malformed file")
reset({})
content = nil
onMiddleClick()
assert(written == nil, "unreadable file")

-- no file yet: create it
reset({})
exists, content = false, nil
onMiddleClick()
assert(written.tasks[1].text == "x")

-- panel open: hand over, do not write
reset({})
watchers.todo_open(true)
store.todo_open = true
clip = "from bar"
onMiddleClick()
assert(written == nil and store.todo_add.text == "from bar" and store.todo_add.nonce == 42)
print("widget_quickadd_test OK")
