-- module: content.luau shared.luau
-- Content tab engine (content.luau) with the host stubbed: glob parsing, the
-- tool argv, validation of the tool's output, grouping, and one search from
-- start to finish through stubbed runAsync / readFileAsync. Run through
-- tests/file-search/run.sh.

local function eq(a, b, m) if a ~= b then error(m .. ": got " .. tostring(a) .. " want " .. tostring(b), 2) end end

local DIR = "/data"
local files, runs, ms, config, tools, killed, redraws, reads, saves
ui = setmetatable({}, { __index = function(_, kind)
    return function(props, children) return { kind = kind, props = props or {}, children = children } end
end })
panel = { openContextMenu = function() end, close = function() end }

local function boot(seed)
    files, runs, killed, reads = seed or {}, {}, {}, {}
    ms, redraws, config, saves = 1e9, 0, {}, 0
    tools = { rg = true, timeout = true, nice = true, grep = true, find = true }
    noctalia = {
        readFile = function(p) return files[p] end,
        writeFile = function(p, t) files[p] = t return true end,
        removeFile = function(p) files[p] = nil return true end,
        fileExists = function(p)
            local name = p:match("^/usr/bin/([^/]+)$")
            if name then return tools[name] == true end
            return files[p] ~= nil or p == "/home/u" or p == "/home/u/proj"
        end,
        listDir = function() local names = {} for k in pairs(files) do table.insert(names, (k:gsub("^/data/", ""))) end return names end,
        getConfig = function(key) return config[key] end,
        expandPath = function(p) return (p:gsub("^~", "/home/u")) end,
        nowMs = function() return ms end,
        pluginDataDir = function() return DIR end,
        tr = function(key) return key end,
        log = function() end,
        notify = function() end,
        copyToClipboard = function() end,
        openPath = function() end,
        revealPath = function() end,
        readFileAsync = function(p, cb) table.insert(reads, { path = p, cb = cb }) return true end,
        runAsync = function(argv, cb, timeout)
            if type(argv) == "table" and argv[1] == "pkill" then table.insert(killed, argv[4]) return true end
            table.insert(runs, { argv = argv, cb = cb, timeout = timeout })
            return true
        end,
    }
    local cache = {}
    require = function(path)
        local name = path:gsub("^%./", "")
        if cache[name] == nil then cache[name] = assert(loadstring(MODULES[name], "=" .. name))() end
        return cache[name]
    end
    local content = require("./content.luau")
    content.onOpen(function() redraws += 1 end, function() saves += 1 end)
    return content
end

local function has(list, value)
    for _, item in ipairs(list) do if item == value then return true end end
    return false
end

local content = boot()

-- ── globs ──
do
    local inc, exc = content.parseGlobs("*.txt, !*.min.js  .md !.log bad\1glob")
    eq(table.concat(inc, " "), "*.txt *.md", "includes")
    eq(table.concat(exc, " "), "*.min.js *.log", "excludes")
    local long = string.rep("a", 81)
    eq(#content.parseGlobs(long), 0, "over-long glob dropped")
end

-- ── editor command ──
do
    local path = "/home/u/my dir/it's.toml"
    eq(content.editorCommand("vim", path, "148"), "vim +148 '/home/u/my dir/it'\\''s.toml'", "vim: +line, quoted path")
    eq(content.editorCommand(nil, "/a/b", "3"), "vim +3 '/a/b'", "default vim")
    eq(content.editorCommand("/usr/bin/nvim", "/a/b", "3"), "/usr/bin/nvim +3 '/a/b'", "full path")
    eq(content.editorCommand("code", "/a/b", "3"), "code -g '/a/b:3'", "code")
    eq(content.editorCommand("hx", "/a/b", "3"), "hx '/a/b:3'", "helix")
    eq(content.editorCommand("vim; rm -rf ~", "/a/b", "3"), "vim +3 '/a/b'", "odd editor falls back to vim")
    eq(content.editorCommand("$(x)", "/a/b", "3"), "vim +3 '/a/b'", "substitution falls back")
end

-- ── argv ──
do
    local follow = { tool = "/usr/bin/rg", pattern = "x", regex = false, matchCase = false, folder = "/h",
        include = {}, exclude = {}, dirs = {}, hidden = false, nonce = "n1x1", engine = "rg", follow = true }
    local rgArgs = content.buildArgs(follow)
    assert(has(rgArgs, "-L") and not has(rgArgs, "--one-file-system"), "rg: -L, no --one-file-system")
    follow.follow = false
    rgArgs = content.buildArgs(follow)
    assert(not has(rgArgs, "-L") and has(rgArgs, "--one-file-system"), "rg: default stays on one filesystem")
    follow.engine, follow.follow = "grep", true
    assert(has(content.buildArgs(follow), "-R") and not has(content.buildArgs(follow), "-r"), "grep: -R")
end
do
    local base = { tool = "/usr/bin/rg", pattern = "-x; rm -rf ~", regex = false, matchCase = false,
        folder = "/home/u/my dir", include = { "*.py" }, exclude = { "*.log" }, dirs = { "node_modules" },
        hidden = false, nonce = "n1x1" }
    base.engine = "rg"
    local args = content.buildArgs(base)
    eq(args[1], "/usr/bin/rg", "tool first")
    eq(args[#args], "/home/u/my dir", "folder last")
    eq(args[#args - 1], "--", "-- before the folder")
    eq(args[#args - 3], "-e", "pattern behind -e")
    eq(args[#args - 2], "-x; rm -rf ~", "pattern is one argument")
    assert(has(args, "-F") and has(args, "-S") and not has(args, "--hidden"), "fixed + smart case")
    assert(has(args, "!*.log") and has(args, "!node_modules") and has(args, "!n1x1") and has(args, "*.py"), "globs")
    base.regex, base.matchCase, base.hidden = true, true, true
    args = content.buildArgs(base)
    assert(not has(args, "-F") and has(args, "-s") and has(args, "--hidden"), "regex, case, hidden")

    base.engine, base.tool, base.regex, base.matchCase, base.hidden = "grep", "/usr/bin/grep", false, false, false
    args = content.buildArgs(base)
    assert(has(args, "-F") and has(args, "-i"), "grep: fixed text, lower case ignores case")
    assert(has(args, "--include=*.py") and has(args, "--exclude=*.log") and has(args, "--exclude-dir=node_modules")
        and has(args, "--exclude=n1x1") and has(args, "--exclude-dir=.*"), "grep globs")
    base.pattern, base.regex = "Foo\\D", true
    args = content.buildArgs(base)
    assert(has(args, "-P") and has(args, "-i") == false, "grep: an upper-case letter keeps case")
    base.pattern = "foo\\D"
    assert(has(content.buildArgs(base), "-i"), "grep: an escape like \\D is not an upper-case letter")
    base.folder = "/home/u/.config"
    assert(not has(content.buildArgs(base), "--exclude-dir=.*"), "hidden start folder is not excluded")
end

-- ── output validation ──
local function parseOutput(text, folder)
    local records, dropped = {}, 0
    for line in text:gmatch("[^\n]+") do
        local record = content.parseLine(line, folder)
        if record ~= nil then table.insert(records, record) else dropped += 1 end
    end
    return records, dropped
end

do
    local folder = "/home/u/proj"
    local out = table.concat({
        "/home/u/proj/a.txt\0" .. "3:hello  world",
        "/home/u/proj/sub dir/b.lua\0" .. "12:\ttab\1ctl",
        "/etc/passwd\0" .. "1:outside",                   -- not under the folder
        "/home/u/proj/../x\0" .. "1:dotdot",              -- ".." part
        "/home/u/proj/c\rd\0" .. "1:control in path",     -- control character in the path
        "/home/u/proj/ok\0" .. "7:" .. string.rep("é", 300),
        "/home/u/proj/e\0" .. "5:bad \255\254 utf8",
        "forged line without separator",
        "/home/u/proj/proj-evil\0" .. "2:ok",
    }, "\n")
    local records, dropped = parseOutput(out, folder)
    local paths = {}
    for _, r in ipairs(records) do table.insert(paths, r.path .. ":" .. r.line) end
    eq(table.concat(paths, "|"),
        "/home/u/proj/a.txt:3|/home/u/proj/sub dir/b.lua:12|/home/u/proj/ok:7|/home/u/proj/proj-evil:2", "kept records")
    eq(dropped, 5, "dropped records")
    eq(records[1].text, "hello  world", "text kept")
    eq(records[2].text, "tab ctl", "control characters and leading blanks go")
    eq(utf8.len(records[3].text), content.SNIPPET_MAX + 1, "snippet cut with an ellipsis")
    -- A multi-byte character split by `cut` is repaired, not dropped.
    local split = ("é"):sub(1, 1)
    local repaired = parseOutput("/home/u/proj/s\0" .. "1:abc" .. split, folder)
    eq(repaired[1] and repaired[1].text, "abc", "split character repaired")
    eq(#parseOutput("/x/y\0" .. "1:z", "/"), 1, "folder / accepts any absolute path")
end

-- ── grouping, display ──
do
    local groups = content.group({
        { path = "/a", line = 1, text = "x" }, { path = "/b", line = 2, text = "y" }, { path = "/a", line = 9, text = "z" },
    })
    eq(#groups, 2, "two files")
    eq(#groups[1].matches, 2, "matches merged under the first-seen file")
    eq(content.shortPath("/home/u/proj/a/b.txt", "/home/u/proj"), "a/b.txt", "relative path")
    local long = "/home/u/proj/" .. string.rep("d/", 60) .. "f.txt"
    assert(utf8.len(content.shortPath(long, "/home/u/proj")) <= 70, "long path shortened")
    assert(content.shortPath(long, "/home/u/proj"):match("f%.txt$"), "the file name stays")
    assert(content.validFolder("/home/u") and not content.validFolder("home") and not content.validFolder("/a\n/b")
        and not content.validFolder("/a//b"), "validFolder")
end

-- ── a search from start to finish ──
do
    content = boot()
    -- The query lives in the UI closure; reach it through render().
    local tree = content.render()
    local function find(node, key)
        if node.props and node.props.key == key then return node end
        for _, child in ipairs(node.children or {}) do
            local hit = find(child, key)
            if hit then return hit end
        end
    end
    local input = find(tree, "ct-query-0")
    input.props.onChange("ab")
    find(content.render(), "ct-go").props.onClick()
    eq(content.state, "idle", "under 3 characters: no search")
    eq(#runs, 0, "nothing started")

    find(content.render(), "ct-query-0").props.onSubmit("needle")
    eq(content.state, "running", "running")
    eq(#runs, 1, "one detached run")
    local argv = runs[1].argv
    eq(runs[1].cb, nil, "detached: no callback")
    eq(argv[1], "/bin/sh", "sh")
    eq(argv[2], "-c", "-c")
    eq(argv[3], content.SEARCH_SCRIPT, "the constant script")
    local nonce = argv[5]:match("content%-([%w]+)%.out$")
    assert(nonce ~= nil, "output file carries the nonce")
    eq(argv[7], tostring(content.TIMEOUT_S), "timeout seconds")
    eq(argv[8], tostring(content.MAX_LINES), "max lines")
    eq(argv[9], "/usr/bin/nice", "nice")
    eq(argv[10], "/usr/bin/timeout", "timeout binary")
    eq(argv[11], "/usr/bin/rg", "rg preferred")
    assert(has(argv, "!" .. nonce), "nonce rides in the tool argv")
    eq(argv[#argv], "/home/u", "searches home first")
    assert(content.needsTick(), "tick on while running")

    -- Poll: nothing before POLL_MS, a read after it; a partial output shows at once.
    content.step()
    eq(#reads, 1, "first poll")
    files[DIR .. "/content-" .. nonce .. ".out"] = "x"
    reads[1].cb("/home/u/a.txt\0" .. "1:needle one\n/home/u/b.txt\0" .. "4:needle two\n")
    content.step() -- the next frame tick parses what was read
    eq(content.state, "running", "still running")
    eq(content.fileCount, 2, "two files so far")
    ms += 100
    content.step()
    eq(#reads, 1, "no poll before POLL_MS")

    -- The marker shows up: the next read finishes the job.
    ms += 400
    files[DIR .. "/content-" .. nonce .. ".done"] = "done"
    files[DIR .. "/content-" .. nonce .. ".out.rc"] = "0\n"
    content.step()
    eq(#reads, 2, "second poll")
    reads[2].cb("/home/u/a.txt\0" .. "1:needle one\n/home/u/b.txt\0" .. "4:needle two\n/home/u/b.txt\0" .. "9:needle three\n")
    content.step()
    eq(content.state, "done", "done")
    eq(#content.group({}), 0, "sanity")
    assert(not content.needsTick(), "tick off when done")
    eq(files[DIR .. "/content-" .. nonce .. ".done"], nil, "job files removed")
    assert(redraws > 0, "redrawn")

    -- A new search while one runs kills the old one.
    find(content.render(), "ct-query-0").props.onSubmit("second")
    local first = runs[2].argv[5]:match("content%-([%w]+)%.out$")
    find(content.render(), "ct-query-0").props.onSubmit("third")
    eq(killed[1], first, "pkill names the old nonce")
    eq(#runs, 3, "third run started")

    -- Timeout (rc 124) and a bad pattern (rc 2, no output).
    local third = runs[3].argv[5]:match("content%-([%w]+)%.out$")
    ms += 500
    files[DIR .. "/content-" .. third .. ".done"] = "done"
    files[DIR .. "/content-" .. third .. ".out.rc"] = "2\n"
    files[DIR .. "/content-" .. third .. ".out.err"] = "regex parse error: unclosed group\nmore\n"
    content.step()
    reads[#reads].cb("")
    content.step()
    eq(content.state, "error", "rc 2 without output is an error")
    eq(content.errDetail, "regex parse error: unclosed group", "first stderr line")

    find(content.render(), "ct-query-0").props.onSubmit("fourth")
    local fourth = runs[4].argv[5]:match("content%-([%w]+)%.out$")
    ms += 500
    files[DIR .. "/content-" .. fourth .. ".done"] = "done"
    files[DIR .. "/content-" .. fourth .. ".out.rc"] = "124\n"
    content.step()
    reads[#reads].cb("/home/u/a.txt\0" .. "1:partial\n")
    content.step()
    eq(content.state, "timeout", "rc 124 is a timeout")
    eq(#content.group({}), 0, "sanity")

    -- A job that never writes its marker is dropped at the deadline.
    find(content.render(), "ct-query-0").props.onSubmit("fifth")
    ms += content.DEADLINE_MS + 1
    content.step()
    eq(content.state, "timeout", "deadline")
    eq(killed[#killed], runs[5].argv[5]:match("content%-([%w]+)%.out$"), "deadline kills the job")

    -- Closing the panel stops a running search.
    find(content.render(), "ct-query-0").props.onSubmit("sixth")
    content.onClose()
    eq(content.state, "idle", "closed: idle")
    eq(killed[#killed], runs[6].argv[5]:match("content%-([%w]+)%.out$"), "close kills the job")

    -- A big output is parsed a few lines per tick, never all in one callback.
    do
        find(content.render(), "ct-query-0").props.onSubmit("big")
        local big = runs[#runs].argv[5]:match("content%-([%w]+)%.out$")
        ms += 500
        content.step()
        local lines = {}
        for i = 1, 100 do
            lines[i] = "/home/u/f" .. i .. ".txt\0" .. i .. ":big\n"
        end
        reads[#reads].cb(table.concat(lines))
        content.step()
        eq(content.fileCount, content.PARSE_STEP, "one tick parses PARSE_STEP lines")
        for _ = 1, 10 do content.step() end
        eq(content.fileCount, 100, "later ticks parse the rest")
        content.cancel()
    end
end

-- ── an option change repeats a search that was made ──
do
    content = boot()
    local function find(node, key)
        if node.props and node.props.key == key then return node end
        for _, child in ipairs(node.children or {}) do
            local hit = find(child, key)
            if hit then return hit end
        end
    end
    find(content.render(), "ct-case").props.onClick()
    eq(#runs, 0, "no search yet: an option does not start one")
    find(content.render(), "ct-query-0").props.onSubmit("needle")
    eq(#runs, 1, "first search")
    find(content.render(), "ct-case").props.onClick()
    eq(#runs, 2, "Aa repeats the search")
    assert(has(runs[2].argv, "-S"), "the second Aa press turned case matching off again")
    find(content.render(), "ct-type-text").props.onClick()
    eq(#runs, 3, "a type button repeats it")
    assert(has(runs[3].argv, "*.md"), "with the text globs included")
    find(content.render(), "ct-type-text").props.onClick()
    assert(has(runs[4].argv, "!*.md"), "second click excludes")
    find(content.render(), "ct-regex").props.onClick()
    assert(not has(runs[5].argv, "-F"), "regex repeats it")
    content.setFolder("/home/u/proj")
    eq(runs[6].argv[#runs[6].argv], "/home/u/proj", "a new folder repeats it")
    -- Reopening the panel forgets the earlier search.
    content.onClose()
    content.onOpen(function() end)
    find(content.render(), "ct-case").props.onClick()
    eq(#runs, 6, "after reopening, no automatic search")
end

-- ── engines missing ──
do
    content = boot()
    tools.rg = false
    local function submit(text)
        local function find(node, key)
            if node.props and node.props.key == key then return node end
            for _, child in ipairs(node.children or {}) do
                local hit = find(child, key)
                if hit then return hit end
            end
        end
        find(content.render(), "ct-query-0").props.onSubmit(text)
    end
    submit("needle")
    eq(runs[1].argv[11], "/usr/bin/grep", "grep when rg is missing")
    tools.grep = false
    submit("needle")
    eq(content.errKey, "content_err_engine", "no engine")
    tools.grep, tools.timeout = true, false
    submit("needle")
    eq(content.errKey, "content_err_timeout", "no timeout binary")
end

-- ── folder ──
do
    content = boot()
    eq(content.setFolder("relative"), false, "relative folder refused")
    eq(content.setFolder("/a\nb"), false, "control character refused")
    eq(content.setFolder("/home/u/proj"), true, "plain folder accepted")
    eq(content.folder, "/home/u/proj", "folder set")
    -- The menu rejects a context outside the folder.
    local hostOpen
    noctalia.openPath = function(p) hostOpen = p end
    content.menuAction("open", "3:/etc/passwd")
    eq(hostOpen, nil, "outside the folder: ignored")
end

print("content_test OK")

-- ── the state is saved and restored ──
do
    content = boot()
    local function find(node, key)
        if node.props and node.props.key == key then return node end
        for _, child in ipairs(node.children or {}) do
            local hit = find(child, key)
            if hit then return hit end
        end
    end
    find(content.render(), "ct-regex").props.onClick()
    find(content.render(), "ct-type-text").props.onClick()
    find(content.render(), "ct-custom-0").props.onChange("*.toml")
    find(content.render(), "ct-query-0").props.onSubmit("Border")
    assert(saves >= 3, "options and a search ask the panel to save")
    local snap = content.snapshot()
    eq(snap.query, "Border", "snapshot query")
    eq(snap.regex, true, "snapshot regex")
    eq(snap.types.text, 1, "snapshot type")
    eq(snap.custom, "*.toml", "snapshot custom")
    -- A new run of the plugin: everything comes back, nothing is searched.
    content = boot()
    content.restore({ query = "Border", folder = "/nope\1", regex = true, case = true,
        types = { text = 2, bogus = 1, code = 7 }, custom = "*.toml" })
    local again = content.snapshot()
    eq(again.query, "Border", "query back")
    eq(again.regex, true, "regex back")
    eq(again.case, true, "case back")
    eq(again.types.text, 2, "type back")
    eq(again.types.bogus, nil, "unknown type dropped")
    eq(again.types.code, nil, "bad state dropped")
    eq(again.custom, "*.toml", "custom back")
    assert(again.folder ~= "/nope\1", "a bad folder is refused")
    eq(find(content.render(), "ct-query-1").props.value, "Border", "the field shows it")
    eq(content.state, "idle", "no automatic search")
    eq(#runs, 0, "nothing started")
    content.restore({ query = "other" })
    eq(content.snapshot().query, "Border", "restore runs once")
end
