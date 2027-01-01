-- The Tasking window: one window for any tasking system. This part shows the tasks. The next ones each connect a
-- tasking system: MOOSE, a mission maker's own tasks, and Foothold.
do
  CommsUI.tasks = {}

  local report, once = Tools.report, Tools.once
  local systems, windowMade, windowReady = {}, false, false
  local myTasks = {}                                  -- by player number, for the line above the list
  local finished, KEEP = {}, 30                       -- finished tasks, the newest first
  local tabs, tabNumber, MINE, DONE = {}, {}, 2, 3    -- the tabs: one or more with open tasks, then My Task and Finished

  -- An error in one tasking system must not stop the others
  local function try(system, what, ...)
    if not system[what] then return nil end
    local result = { pcall(system[what], ...) }
    if not result[1] then
      once("PROBLEM in " .. system.name .. ", " .. what .. ": " .. tostring(result[2]))
      return false, "Something went wrong on the server."
    end
    return result[2], result[3]
  end

  local function forPlayer(player)
    local list = {}
    player.unit = CommsUI.unit(player)
    for _, system in ipairs(systems) do
      if system.side == nil or system.side == player.side then list[#list + 1] = system end
    end
    return list
  end

  -- The window. A tasking system gives a list of tasks for one player. Each task has:
  --   id, name, status ("Open", "Active"), threat, targets, pilots, distance, details (lines),
  --   tab = the name of its tab, for a system that has a list of tabs (system.tabs),
  --   mine = true when the player is on it, actions = { { id, name, button, note } } for the My Task page
  local function rowsFor(player)
    local rows, names = {}, {}
    myTasks[player.id] = names
    for _, system in ipairs(forPlayer(player)) do
      local tasks = player.unit and try(system, "tasks", player)
      for _, task in ipairs(type(tasks) == "table" and tasks or {}) do
        if task.id == nil or task.name == nil then once("PROBLEM in " .. system.name .. ": a task without an id or a name must not happen"); task.id, task.name = task.id or "?", task.name or "?" end
        local key = system.number .. ":" .. task.id
        local function row(page, id, text, does, action)
          return { page = page, id = id, extra = action ~= nil, name = text, status = "", details = task.details, system = system, task = task, does = does, action = action }
        end
        local main = row(tabNumber[task.tab or "Open"] or 1, "open:" .. key, task.name, "join")
        main.status, main.threat, main.targets, main.pilots, main.distance = task.mine and "Joined" or task.status, task.threat, task.targets, task.pilots, task.distance
        rows[#rows + 1] = main
        if task.mine then
          names[#names + 1] = task.name
          local mine = row(MINE, "mine:" .. key, task.name, "leave")
          mine.status, mine.threat, mine.targets, mine.pilots, mine.distance = "Joined", task.threat, task.targets, task.pilots, task.distance
          rows[#rows + 1] = mine
          for _, action in ipairs(task.actions or {}) do
            local extra = row(MINE, action.id .. ":" .. key, action.name, "act", action)
            rows[#rows + 1] = extra
          end
        end
      end
      -- Other lines a system wants to show, each with its own button
      for _, line in ipairs(player.unit and try(system, "lines", player) or {}) do
        rows[#rows + 1] = { page = tabNumber[line.tab or "Open"] or 1, id = "line:" .. system.number .. ":" .. line.id, extra = line.count ~= true, name = line.name, status = line.status or "",
          pilots = line.pilots, details = line.details, system = system, task = line, does = "use", action = line }
      end
    end
    for _, old in ipairs(finished) do
      if old.side == nil or old.side == player.side then
        rows[#rows + 1] = { page = DONE, id = "done:" .. old.key, name = old.name, status = old.result, pilots = old.pilots, details = old.details }
      end
    end
    return rows
  end

  local function check(player, row)
    if not row.does then return false, "This task is finished." end
    if not CommsUI.unit(player) then return false, "Take a pilot seat first." end
    forPlayer(player)
    if row.does == "join" and row.task.mine then return false, "You are on this task. See the My Task page." end
    if row.does == "use" then return row.task.off == nil, row.task.off end
    if not row.system.check then return true end
    local ok, why = try(row.system, "check", player, row.does, row.task, row.action)
    return ok == true, why
  end

  local function press(player, row)
    forPlayer(player)
    if not player.unit then return false, "Take a pilot seat first." end
    local ok, text = try(row.system, row.does, player, row.task, row.action)
    report(player.name .. ", " .. row.does .. (row.action and " " .. row.action.id or "") .. ", " .. row.task.name .. ": " .. tostring(ok) .. " " .. tostring(text or ""))
    if not ok then return false, text or "It did not work." end
    return text or "Done."
  end

  -- the window asks for the rows first, so the names are already known here
  local function statusFor(player)
    if not CommsUI.unit(player) then return "Take a pilot seat in an aircraft to see the tasks." end
    local mine = myTasks[player.id]
    local text = mine and #mine > 0 and "Your task: " .. table.concat(mine, ", ") or "You have not joined a task."
    for _, system in ipairs(forPlayer(player)) do
      local more = try(system, "note", player)
      if type(more) == "string" then text = text .. "     " .. more end
    end
    return text
  end

  local function makeWindow()
    windowReady = true
    for _, system in ipairs(systems) do
      for _, name in ipairs(system.tabs and #system.tabs > 0 and system.tabs or { "Open" }) do
        if not tabNumber[name] and #tabs < 5 then tabs[#tabs + 1] = name; tabNumber[name] = #tabs
        elseif not tabNumber[name] then report("PROBLEM: there is no room for the tab '" .. tostring(name) .. "' of '" .. system.name .. "'. Five is the most. Its tasks are on the first tab") end
      end
    end
    MINE, DONE = #tabs + 1, #tabs + 2
    tabs[MINE], tabs[DONE] = "My Task", "Finished"
    local good, warning, accent = "good", "warning", "accent"
    CommsUI.window{
      id = "tasking", title = "TASKING", refresh = 2, detailLines = 7,
      pages = tabs,
      columns = {
        { id = "name",     title = "Task",     width = 41 },
        { id = "status",   title = "Status",   width = 12, middle = true,
          colours = { Open = good, Active = accent, Joined = accent, ["Under way"] = accent, Request = accent, Asked = accent, Party = good, Success = good, Failed = warning, Cancelled = warning } },
        { id = "threat",   title = "Threat",   width = 10, middle = true, colours = { High = warning } },
        { id = "targets",  title = "Targets",  width = 10, middle = true },
        { id = "pilots",   title = "Pilots",   width = 9, middle = true },
        { id = "distance", title = "Distance", width = 11, middle = true },
      },
      rows = rowsFor, status = statusFor,
      buttons = { {
        id = "do",
        text = function(_, row) return row.action and row.action.button or ({ join = "Join", leave = "Leave" })[row.does] or "-" end,
        check = check, action = press,
        -- Some tasking systems have a warning before a pilot leaves
        confirm = function(_, row) return row.does == "leave" and row.task.leaveQuestion or nil end,
      } },
    }
  end

  local function connect(system)
    systems[#systems + 1] = system
    system.number = #systems
    -- A moment later, so that every system connected in the same script can add its tabs
    if not windowMade then windowMade = true; timer.scheduleFunction(function() try({ name = "the window", make = makeWindow }, "make") end, nil, timer.getTime() + 0.5) end
    report("'" .. system.name .. "' is connected")
  end

  local function finish(system, id, name, result, pilots, details)
    table.insert(finished, 1, { side = system.side, key = system.number .. ":" .. id, name = name, result = result, pilots = pilots, details = details })
    finished[KEEP + 1] = nil
    report(name .. " (" .. system.name .. ") ended: " .. result)
  end

  ---- For other tasking systems: connect your own to the window. The guide has the form of a task
  function CommsUI.tasks.connect(system)
    local bad
    if type(system) ~= "table" then bad = "it needs a table"
    elseif type(system.name) ~= "string" then bad = "it needs a name"
    else
      for _, name in ipairs({ "tasks", "join", "leave" }) do if type(system[name]) ~= "function" then bad = "it needs a function called '" .. name .. "'" end end
      for _, name in ipairs({ "check", "act", "lines", "use", "note" }) do if system[name] ~= nil and type(system[name]) ~= "function" then bad = "'" .. name .. "' must be a function" end end
      if system.lines and not system.use then bad = "'lines' also needs a function called 'use'" end
      if system.tabs ~= nil and type(system.tabs) ~= "table" then bad = "'tabs' must be a list of names" end
      if system.side ~= nil and not Tools.sideOf(system.side) then bad = "'side' must be \"blue\" or \"red\"" end
    end
    if bad then report("PROBLEM in CommsUI.tasks.connect" .. (type(system) == "table" and system.name and " for '" .. tostring(system.name) .. "'" or "") .. ": " .. bad) return nil end
    if system.side ~= nil then system.side = Tools.sideOf(system.side) end
    connect(system)
    local link = {}
    function link.finished(id, name, result, pilots, details) finish(system, tostring(id), tostring(name), tostring(result), pilots and tostring(pilots) or "", type(details) == "table" and details or {}) end
    return link
  end

  -- Helpers that another system may use as well
  CommsUI.tasks.tools = { threat = function(place, side) return Threat.near(place, Tools.sideOf(side)) end, coordinates = Tools.coordinates,
    distance = Tools.distance, wrap = Tools.wrap, free = Places.free, noTrees = Places.noTrees }

  Tasks.connect, Tasks.finish = connect, finish
  function Tasks.isTooLate(tab) return windowReady and not tabNumber[tab] end      -- a new tab, after the window was made
end
