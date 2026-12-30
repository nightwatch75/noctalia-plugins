-- module: launcher.luau storage.luau dates.luau
-- /todo <text>: one row, Enter adds the task (to the file, or to the open
-- panel).
local loaded = {}
function require(path)
    local name = path:match("([%w_]+%.luau)$")
    loaded[name] = loaded[name] or loadstring(MODULES[name])()
    return loaded[name]
end

local written, results, store, notes, errors = nil, nil, {}, {}, {}
local ok = true
launcher = { setResults = function(q, r) results = { query = q, rows = r } end }
noctalia = {
    getConfig = function() return nil end,
    expandPath = function(p) return p end,
    tr = function(key) return key end,
    string = { trim = function(v) return (v:match("^%s*(.-)%s*$")) end },
    fileExists = function() return true end,
    mkdirAll = function() return true end,
    readFile = function() return "stub" end,
    writeFile = function(path, data) written = { path = path, data = data }; return ok end,
    json = { decode = function() return { tasks = {} } end, encode = function(t) return t end },
    notify = function(_, body) table.insert(notes, body) end,
    notifyError = function(_, body) table.insert(errors, body) end,
    nowMs = function() return 7 end,
    state = { get = function(k) return store[k] end, set = function(k, v) store[k] = v end },
}
loadstring(MODULE_SRC)()

onQuery("   ")
assert(#results.rows == 1 and results.rows[1].id == nil, "hint row, nothing to run")
onActivate(results.rows[1].id)
assert(written == nil)

onQuery(" buy  milk ")
assert(results.query == " buy  milk ", "answers the query it got")
assert(results.rows[1].id == "add" and results.rows[1].title == "buy milk")
onActivate("add")
assert(written.path == "~/Documents/Todo/todo.json", written.path)
assert(written.data.tasks[1].text == "buy milk")
assert(notes[1] == "buy milk")

written = nil
onActivate("add")
assert(written == nil, "the same text is not added twice")

store.todo_open = true
onQuery("call Ann")
onActivate("add")
assert(written == nil and store.todo_add.text == "call Ann" and store.todo_add.nonce == 7)

store.todo_open = false
ok = false
onQuery("x")
onActivate("add")
assert(errors[1] == "quick_add_failed" and #notes == 2)
print("launcher_test OK")
