-- module: service.luau
-- "Session waits for you" notification (waiting_notify): one per session that
-- newly starts waiting, none for those already waiting at the first poll, and
-- the button focuses that session. Run through tests/claude-cockpit/run.sh.

local config = { waiting_notify = true, usage_refresh_interval = 2 }
local sent, errors, focused = {}, {}, {}
local nextGroups
local focusOk = true

local live = {
    refresh = function(done) done(nextGroups, nil) end,
    focus = function(s, done) table.insert(focused, s.pid); done(focusOk) end,
}
require = function() return live end
noctalia = {
    pluginDir = function() return "/p" end,
    commandExists = function() return false end, -- no usage fetch in this test
    getConfig = function(k) return config[k] end,
    setUpdateInterval = function() end,
    state = { set = function() end, get = function() return nil end, watch = function() end },
    layer = { show = function() end, hide = function() end },
    log = function() end,
    tr = function(k) return k end,
    notify = function(title, body, opts) table.insert(sent, { title = title, body = body, opts = opts }) end,
    notifyError = function(_, body) table.insert(errors, body) end,
}
assert(loadstring(MODULE_SRC))()

local function session(id, pid, why) return { id = id, pid = pid, name = "name-" .. id, waitingFor = why or "" } end
local function poll(...) nextGroups = { waiting = { ... } }; update() end

poll(session("a", 1))
assert(#sent == 0, "already waiting at first poll: silent")
poll(session("a", 1), session("b", 2, "permission"))
assert(#sent == 1, "one notification for the new one")
assert(sent[1].title == "name-b" and sent[1].body == "permission")
assert(sent[1].opts.actions[1].id == "focus" and sent[1].opts.onAction == "onNotifyAction")
assert(sent[1].opts.context == "b")
poll(session("a", 1), session("b", 2, "permission"))
assert(#sent == 1, "no repeat while still waiting")
poll(session("a", 1))
poll(session("a", 1), session("b", 2))
assert(#sent == 2 and sent[2].body == "live_waiting", "waits again: notifies again")

onNotifyAction("focus", "b")
assert(focused[1] == 2, "focuses that session")
focusOk = false
onNotifyAction("focus", "b")
assert(errors[1] == "err_focus_failed")
poll()
onNotifyAction("focus", "b")
assert(errors[2] == "err_focus_failed" and #focused == 2, "gone session: error, no focus")

config.waiting_notify = false
onConfigChanged()
poll(session("c", 3))
assert(#sent == 2, "off: silent")
config.waiting_notify = true
poll(session("c", 3))
assert(#sent == 2, "turned on again: current waiters are silent")
print("service_notify_test OK")
