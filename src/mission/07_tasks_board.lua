-- A mission maker's own tasks, on boards. This needs no MOOSE.
do
  local report, once, connect, finish, clock = Tools.report, Tools.once, Tasks.connect, Tasks.finish, Tools.clock
  local wrap, degreesOf, milesTo, sideOf, listOf, problemIn = Tools.wrap, Tools.coordinates, Tools.distance, Tools.sideOf, Tools.listOf, Tools.problemIn
  local resolve, destination, placeName, templateOf, placeCopy, BIG = Places.resolve, Places.destination, Places.nameOf, Places.templateOf, Places.placeCopy, Places.BIG
  local threatNear, levelFor, WORDS = Threat.near, Threat.ofUnit, Threat.WORDS

  -- What each setting must be
  local TASK = { name = "string", short = "string", target = "any", details = "string", tab = "string", limit = "number", aircraft = "any", threat = "any",
    position = "boolean", auto = "boolean", time = "number", can = "function", onJoin = "function", onLeave = "function", onEnd = "function", actions = "table", remove = "any",
    deliver = "any", to = "any", within = "number" }
  local REQUEST = { name = "string", short = "string", details = "string", tab = "string", create = "function", can = "function", aircraft = "any", join = "boolean", wait = "number", playerWait = "number", most = "number", idle = "number",
    spawn = "any", zone = "any", task = "table", keepShape = "boolean", deliver = "any", to = "any", within = "number" }
  local ACTION = { name = "string", short = "string", button = "string", run = "function", can = "function" }

  -- Supply tasks. 'deliver' is a cargo name, a list of names, or { name = number }. Returns a list, or nil and what is wrong
  local function wantsOf(value)
    local wants = {}
    for key, one in pairs(type(value) == "table" and value or { value }) do
      local name, need = one, nil
      if type(key) == "string" then name, need = key, one end
      if type(name) ~= "string" or need ~= nil and (type(need) ~= "number" or need < 1) then return nil, "'deliver' must be a cargo name, a list of names, or names with a number, such as { Avenger = 2 }" end
      wants[#wants + 1] = { name = name, find = name:lower(), need = need and math.floor(need), have = 0 }
    end
    if #wants == 0 then return nil, "'deliver' is empty" end
    table.sort(wants, function(a, b) return a.name < b.name end)
    return wants
  end

  local lastMark = 740000
  local function above(place, metres) return { x = place.x, y = land.getHeight({ x = place.x, y = place.z }) + (metres or 0), z = place.z } end
  local READY = {                                     -- buttons that need only their name
    mark = { name = "Mark the target on the F10 map", short = "Mark", button = "Mark", run = function(player, task)
      local place = task:place()
      if not place then return false, "The position of the target is not known." end
      lastMark = lastMark + 1
      trigger.action.markToGroup(lastMark, task.name, above(place), player.unit:getGroup():getID(), true)
      return "The target is marked on your F10 map."
    end },
    smoke = { name = "Put smoke on the target", short = "Smoke", button = "Smoke", run = function(_, task)
      local place, now = task:place(), timer.getTime()
      if not place then return false, "The position of the target is not known." end
      if now < (task.smokeUntil or 0) then return false, "There is smoke already. It can be renewed after five minutes." end
      task.smokeUntil = now + 300
      trigger.action.smoke(above(place), task.wants and trigger.smokeColor.Green or trigger.smokeColor.Red)
      return (task.wants and "Green" or "Red") .. " smoke is on the target."
    end },
    flare = { name = "Fire a flare over the target", short = "Flare", button = "Flare", run = function(_, task)
      local place = task:place()
      if not place then return false, "The position of the target is not known." end
      trigger.action.signalFlare(above(place, 5), trigger.flareColor.Red, 0)
      return "A flare is over the target."
    end },
  }

  function CommsUI.tasks.board(title, options)
    local board = { name = tostring(title or "Tasks") }
    local system = { name = board.name, tabs = {} }
    local tasks, requests, signedUp, lastId = {}, {}, {}, 0
    local function complain(what, why) report("PROBLEM in board '" .. board.name .. "', " .. what .. ": " .. why) end

    options = options or {}
    local wrong = problemIn(options, { side = "any", limit = "number", tab = "string", tabs = "table" })
    if wrong then complain("its settings", wrong); options = {} end
    board.side = sideOf(options.side)
    if not board.side then complain("its settings", "'side' must be \"blue\" or \"red\""); board.side = coalition.side.BLUE end
    system.side = board.side

    local function useTab(name)
      for _, one in ipairs(system.tabs) do if one == name then return end end
      system.tabs[#system.tabs + 1] = name
      if Tasks.isTooLate(name) then complain("tab '" .. name .. "'", "tabs must be known when the mission starts. Name them in the board's 'tabs' setting. Its tasks are on the first tab for now") end
    end
    for _, name in ipairs(options.tabs or {}) do useTab(tostring(name)) end

    -- A designer's own function. An error in it is reported once, and never reaches the player or other tasks
    local function own(what, fn, ...)
      local result = { pcall(fn, ...) }
      if not result[1] then once("PROBLEM in board '" .. board.name .. "', " .. what .. ": " .. tostring(result[2])) return nil, "Something went wrong on the server.", true end
      return result[2], result[3]
    end
    local function person(player) return { id = player.id, name = player.name, side = player.side, unit = player.unit or CommsUI.unit(player) } end

    local function aircraftProblem(allowed, player)
      if not allowed then return nil end
      local description = player.unit:getDesc()
      for _, kind in ipairs(allowed) do
        if kind == player.unit:getTypeName() or kind == "airplane" and description.category == Unit.Category.AIRPLANE or kind == "helicopter" and description.category == Unit.Category.HELICOPTER then return nil end
      end
      return "This is only for: " .. table.concat(allowed, ", ") .. "."
    end
    local function canProblem(what, fn, ...)
      if not fn then return nil end
      local ok, why = own(what .. ", 'can'", fn, ...)
      if ok ~= true then return tostring(why or "This is not available to you right now.") end
    end

    -----------------------------------------------------------------------
    -- One task
    -----------------------------------------------------------------------
    local Task = {}
    Task.__index = Task

    local function apply(task, settings)
      for key, value in pairs(settings) do
        if key == "target" then
          task.targets, task.total = {}, 0
          for _, one in ipairs(type(value) == "table" and (value.x and { value } or value) or { value }) do task.targets[#task.targets + 1] = { what = one, most = 0 } end
        elseif key == "deliver" then task.wants = wantsOf(value)
        elseif key == "aircraft" then task.aircraft = listOf(value)
        elseif key == "remove" then task.remove = value == true and true or listOf(value ~= false and value or nil)
        elseif key == "actions" then
          task.actions = {}
          for i, one in ipairs(value) do
            local action = type(one) == "string" and READY[one] or one
            local bad = type(action) ~= "table" and "there is no ready-made button called '" .. tostring(one) .. "'" or problemIn(action, ACTION) or not action.name and "it needs a name" or not action.run and "it needs a 'run' function"
            if bad then complain("task '" .. tostring(task.name) .. "', button " .. i, bad)
            elseif #task.actions < 9 then task.actions[#task.actions + 1] = { id = "b" .. i, name = action.name, short = action.short, button = action.button or "Use", run = action.run, can = action.can }
            else complain("task '" .. tostring(task.name) .. "'", "it can have at most 9 buttons") end
          end
        elseif key == "time" then task.ends = timer.getTime() + value * 60
        elseif key == "tab" then task.tab = value; useTab(value)
        elseif key == "threat" then task.threat = value == false and "-" or type(value) == "string" and value or nil
        else task[key] = value end
      end
    end

    -- Supply tasks: where the cargo must go, and how much one set is when the designer gave no number
    local function lookAtSupply(task)
      task.where = destination(task.to, task.within) or task.where
      if not task.where and not task.lost then task.lost = true; complain("task '" .. task.name .. "'", "there is no zone, airfield or object called '" .. tostring(task.to) .. "'") end
      for _, want in ipairs(task.wants) do
        if not want.known and (want.find ~= "troops" and want.find ~= "crates") then
          local count, certain = Cargo.needs(want.name, board.side)
          want.known = count ~= nil
          want.need = want.need or count
          want.tries = (want.tries or 0) + 1
          if not count and want.tries == 15 then
            if certain then complain("task '" .. task.name .. "'", "no cargo system has cargo called '" .. want.name .. "'")
            else report("NOTE in board '" .. board.name .. "', task '" .. task.name .. "': CTLD has no cargo called '" .. want.name .. "'. That is fine if it comes from your own cargo handling. Otherwise, check the name") end
          end
        end
      end
    end
    local function supplied(task)
      for _, want in ipairs(task.wants or {}) do if want.have < (want.need or 1) then return false end end
      return true
    end

    -- Looks at the targets. Only things of the other side, or of nobody, can be "destroyed"
    local function count(task)
      if task.wants then lookAtSupply(task) end
      if not task.targets then return end
      local left, total, waiting, place, objects = 0, 0, false, nil, {}
      for _, one in ipairs(task.targets) do
        local alive, spot, counts = resolve(one.what)
        if alive then
          if spot then place = place or spot end
          for _, object in ipairs(alive) do
            objects[#objects + 1] = object
            if not place then local at = object:getPoint(); place = { x = at.x, z = at.z } end
          end
          if counts and alive[1] and alive[1]:getCoalition() ~= board.side then one.most, one.seen = math.max(one.most, #alive), true end
          if one.seen then left = left + #alive end
        elseif not one.seen then                         -- not there yet: it may be spawned later
          waiting = true
          one.tries = (one.tries or 0) + 1
          if one.tries == 5 then complain("task '" .. task.name .. "'", "there is no group, unit, static or zone called '" .. tostring(one.what) .. "'. The task waits for it") end
        end
        total = total + one.most
      end
      task.left, task.total, task.waiting, task.objects = left, total, waiting, objects
      if place and not task.wants then task.where = place end      -- the last known place stays
    end

    function Task:place() return self.where end
    function Task:isOpen() return tasks[self.id] == self end
    function Task:pilots()
      local list = {}
      for _, player in pairs(self.crew) do list[#list + 1] = person(player) end
      table.sort(list, function(a, b) return a.name < b.name end)
      return list
    end
    -- The names of all who brought something, also when they are not on the task
    function Task:deliveredBy()
      local names = {}
      for name in pairs(self.carriers) do names[#names + 1] = name end
      table.sort(names)
      return names
    end
    function Task:say(text, seconds)
      for _, player in ipairs(self:pilots()) do
        if player.unit then own("message to " .. player.name, trigger.action.outTextForUnit, player.unit:getID(), tostring(text), seconds or 15) end
      end
    end
    function Task:set(settings)
      local bad = problemIn(settings, TASK)
      if not bad and settings.deliver then bad = select(2, wantsOf(settings.deliver)) or not (settings.to or self.to) and "'deliver' also needs 'to'" or nil end
      if bad then return complain("task '" .. self.name .. "', set", bad) end
      if self:isOpen() then
        apply(self, settings)
        if self.wants then self:hear() end
      end
    end

    local function namesOf(task)
      local names = {}
      for _, player in pairs(task.crew) do names[#names + 1] = player.name end
      table.sort(names)
      return names
    end
    local function limitOf(task) return task.limit or options.limit end

    -- Takes away what a task has left behind, a minute after it ended. Never an aircraft with a player in it
    local function tidy(task)
      local names = task.remove == true and {} or task.remove or {}
      if task.remove == true then for _, one in ipairs(task.targets or {}) do names[#names + 1] = one.what end end
      local function look(_, time)
        local again = false
        for _, name in ipairs(names) do
          own("task '" .. task.name .. "', 'remove'", function()
            local wanted = false
            for _, other in pairs(tasks) do for _, one in ipairs(other.targets or {}) do if one.what == name then wanted = true end end end
            if type(name) ~= "string" or wanted then return end                       -- another open task still needs it
            local thing = Group.getByName(name) or Unit.getByName(name) or StaticObject.getByName(name)
            if not thing or not thing:isExist() then return end
            for _, unit in ipairs(thing.getUnits and thing:getUnits() or { thing }) do if unit.getPlayerName and unit:getPlayerName() then again = true return end end
            thing:destroy()
          end)
        end
        return again and time + 60 or nil
      end
      if #names > 0 then timer.scheduleFunction(look, nil, timer.getTime() + 60) end
    end

    local function close(task, result, text)
      if tasks[task.id] ~= task then return end
      local pilots, names, lines = task:pilots(), namesOf(task), {}
      tasks[task.id] = nil
      for id in pairs(task.crew) do signedUp[id] = nil end
      if task.details then wrap(task.details, lines, 3) end
      if text then lines[#lines + 1] = tostring(text) end
      lines[#lines + 1] = "Ended at " .. clock() .. " mission time"
      lines[#lines + 1] = "Pilots: " .. (#names > 0 and table.concat(names, ", ") or "nobody")
      if next(task.carriers) then lines[#lines + 1] = "Delivered by: " .. table.concat(task:deliveredBy(), ", ") end
      finish(system, tostring(task.id), task.name, result, tostring(#names), lines)
      task:say(task.name .. ": " .. result .. (text and ". " .. tostring(text) or ""))
      if task.onEnd then own("task '" .. task.name .. "', 'onEnd'", task.onEnd, result, pilots, task) end
      task.crew = {}
      tidy(task)
    end
    function Task:success(text) close(self, "Success", text) end
    function Task:fail(text) close(self, "Failed", text) end
    function Task:cancel(text) close(self, "Cancelled", text) end

    -- Cargo came off an aircraft, or was taken up again. Told by the cargo part, for every way of loading and unloading
    local function cargoMoved(event)
      if event.player.side ~= board.side then return end
      local open = {}
      for _, task in ipairs(board:tasks()) do
        if task.wants then
          local place, distance = destination(task.to, task.within)
          local function inside(at) return place and (at.x - place.x) ^ 2 + (at.z - place.z) ^ 2 <= distance ^ 2 end
          if inside(event.at) then
            for _, want in ipairs(task.wants) do
              if want.find == event.cargo:lower() or want.find == tostring(event.name):lower() or want.find == (event.troops and "troops" or "crates") then open[#open + 1] = { task = task, want = want, inside = inside } end
            end
          end
        end
      end
      if #open == 0 then return end
      local mine = event.player.id and signedUp[event.player.id]
      table.sort(open, function(a, b) if (a.task == mine) ~= (b.task == mine) then return a.task == mine end return a.task.id < b.task.id end)
      local changed = {}
      for _, load in ipairs(event.loads) do
        if event.what == "loaded" then                    -- taken away from where it was delivered
          for _, one in ipairs(open) do
            if one.want.have > 0 then one.want.have = one.want.have - 1; load.back = one.task; changed[one.task] = one.want break end
          end
        elseif event.height <= (event.unit:getDesc().category == Unit.Category.AIRPLANE and 3000 or 60) then      -- crates thrown from high up do not count
          local best
          for _, one in ipairs(open) do                   -- cargo that was picked up right here is not a delivery
            if load.back == one.task or not one.inside(load.from) then
              if one.want.have < (one.want.need or 1) then best = one break end
              best = best or one
            end
          end
          if best then best.want.have = best.want.have + 1; changed[best.task] = best.want; best.task.carriers[event.player.name] = true end
        end
      end
      for task, want in pairs(changed) do
        report(event.player.name .. ", " .. event.what .. " " .. event.name .. " for '" .. task.name .. "': " .. want.have .. " of " .. (want.need or 1))
        if event.what == "unloaded" and not supplied(task) then
          local text = task.name .. ": " .. want.name .. " " .. math.min(want.have, want.need or 1) .. " of " .. (want.need or 1) .. " delivered."
          task:say(text)
          if mine ~= task then own("message to " .. event.player.name, trigger.action.outTextForUnit, event.unit:getID(), text, 15) end
        elseif event.what == "unloaded" and mine ~= task then
          own("message to " .. event.player.name, trigger.action.outTextForUnit, event.unit:getID(), task.name .. ": everything has arrived. Thank you!", 15)
        end
      end
    end
    local function wantsCargo(side)
      if side ~= board.side then return false end
      for _, task in pairs(tasks) do if task.wants then return true end end
      return false
    end
    local listening = false
    local function startListening()
      if listening then return end
      listening = true
      CommsUI.cargo.listen(cargoMoved, wantsCargo)
      timer.scheduleFunction(function()
        if not Cargo.isConnected() then complain("supply tasks", "they need a cargo script. Connect yours to the Cargo window, for example with CommsUI.cargo.moose(my_ctld)") end
      end, nil, timer.getTime() + 10)
    end

    Task.hear = startListening

    function board:add(settings)
      lastId = lastId + 1
      local task = setmetatable({ id = lastId, crew = {}, carriers = {} }, Task)
      local what = "task '" .. tostring(type(settings) == "table" and settings.name or lastId) .. "'"
      local bad = problemIn(settings, TASK) or not settings.name and "it needs a name" or settings.deliver and not settings.to and "'deliver' also needs 'to', the place where the cargo must go"
        or (settings.to or settings.within) and not settings.deliver and "'to' and 'within' are only for tasks with 'deliver'"
      if not bad and settings.deliver then bad = select(2, wantsOf(settings.deliver)) end
      task.name = "Task " .. lastId
      if bad then complain(what, bad) return task end    -- not shown, but the designer's script can go on
      task.name = settings.name
      apply(task, settings)
      if not task.tab then task.tab = options.tab or "Open"; useTab(task.tab) end
      if task.wants then
        startListening()
        for _, action in ipairs(task.actions or {}) do if READY[action.short and action.short:lower()] then action.name = action.name:gsub("the target", "the drop-off point") end end
      end
      count(task)
      tasks[task.id] = task
      return task
    end

    function board:tasks()
      local list = {}
      for _, task in pairs(tasks) do list[#list + 1] = task end
      table.sort(list, function(a, b) return a.id < b.id end)
      return list
    end

    -- Turns 'spawn' and 'zone' into a 'create' function. Mistakes are found when the mission starts, not when a player asks
    function board:readyMade(settings, what)
      local templates, zones, number = {}, {}, 0
      for _, name in ipairs(listOf(settings.spawn)) do
        local template = templateOf(name)
        local bad = not template and "there is no group called '" .. tostring(name) .. "' in the Mission Editor"
          or template.kind ~= "vehicle" and "'" .. name .. "' is not a ground group. Only ground groups can be used"
          or template.side == board.side and "'" .. name .. "' belongs to the side that asks for it"
          or #template.group.units > BIG and "'" .. name .. "' has " .. #template.group.units .. " units. " .. BIG .. " is the most"
        if bad then complain(what, bad .. ". This one is left out") else
          templates[#templates + 1] = template
          if not template.group.lateActivation then complain(what, "'" .. name .. "' has no Late activation, so the original is on the map as well") end
        end
      end
      for _, name in ipairs(listOf(settings.zone)) do
        if trigger.misc.getZone(name) then zones[#zones + 1] = name else complain(what, "there is no zone called '" .. tostring(name) .. "'. This one is left out") end
      end
      if #templates == 0 then return nil, "none of its groups can be used" end
      if #zones == 0 then return nil, "it needs 'zone' with the name of a trigger zone" end
      local wrong = settings.task and problemIn(settings.task, TASK) or settings.task and settings.task.target and "'target' is chosen by the framework"
      if wrong then return nil, "in 'task', " .. wrong end

      local new, base = {}, settings.short or settings.name:gsub("^[Rr]equest%s+", ""):gsub("^an?%s+", "")
      for key, value in pairs(settings) do new[key] = value end
      new.spawn, new.zone, new.task, new.keepShape, new.most = nil, nil, nil, nil, settings.most or 2
      base = base:sub(1, 1):upper() .. base:sub(2)
      function new.create()
        local group, zone = placeCopy(templates, zones, settings.keepShape)
        if not group then return nil, zone end
        number = number + 1
        local task = { time = 60, remove = true, actions = { "mark", "smoke" } }
        for key, value in pairs(settings.task or {}) do task[key] = value end
        task.name = (task.name or base) .. " " .. number .. ": " .. zone
        task.short = task.short or base .. " " .. number
        task.target = group
        return task
      end
      return new
    end

    -- The same for supplies: 'deliver' and 'to' become a 'create' function. Each request takes a place that has no such task yet
    function board:readySupply(settings, what)
      local wants, bad = wantsOf(settings.deliver)
      if not wants then return nil, bad end
      local places, new, number = {}, {}, 0
      for _, to in ipairs(type(settings.to) == "table" and not settings.to.x and settings.to or settings.to and { settings.to } or {}) do
        if destination(to) then places[#places + 1] = to else complain(what, "there is no zone, airfield or object called '" .. tostring(to) .. "'. This one is left out") end
      end
      if #places == 0 then return nil, "it needs 'to' with the place where the cargo must go" end
      local wrong = settings.task and problemIn(settings.task, TASK) or settings.task and (settings.task.deliver or settings.task.to) and "'deliver' and 'to' belong next to 'task', not inside it"
      if wrong then return nil, "in 'task', " .. wrong end
      for key, value in pairs(settings) do new[key] = value end
      new.deliver, new.to, new.within, new.task, new.most = nil, nil, nil, nil, settings.most or 2
      local base = settings.short or settings.name:gsub("^[Rr]equest%s+", ""):gsub("^an?%s+", "")
      base = base:sub(1, 1):upper() .. base:sub(2)
      local made = {}
      function new.create()
        local free = {}
        for _, to in ipairs(places) do if not (made[to] and made[to]:isOpen()) then free[#free + 1] = to end end
        if #free == 0 then return nil, "Every place already has such a task. Join one of them." end
        number = number + 1
        local to, task = free[math.random(#free)], { time = 90, actions = { "mark", "smoke" } }
        for key, value in pairs(settings.task or {}) do task[key] = value end
        task.name = (task.name or base) .. " " .. number .. ": " .. placeName(to)
        task.short, task.deliver, task.to, task.within = task.short or base .. " " .. number, settings.deliver, to, settings.within
        made[to] = board:add(task)
        return made[to]
      end
      return new
    end

    -- "Request a task": a line with a button that makes a new task
    function board:request(settings)
      local what = "request '" .. tostring(type(settings) == "table" and settings.name or "?") .. "'"
      local bad = problemIn(settings, REQUEST) or not settings.name and "it needs a name" or settings.create and (settings.spawn or settings.deliver) and "use only one of 'spawn', 'deliver' and 'create'" or settings.spawn and settings.deliver and "use only one of 'spawn', 'deliver' and 'create'"
        or not settings.create and not settings.spawn and not settings.deliver and "it needs 'spawn' with the names of groups, 'deliver' with cargo, or a 'create' function"
      if not bad and settings.spawn then settings, bad = self:readyMade(settings, what)
      elseif not bad and settings.deliver then settings, bad = self:readySupply(settings, what) end
      if bad then return complain(what, bad) end
      local request = { id = #requests + 1, next = 0, made = {}, asked = {} }
      for key, value in pairs(settings) do request[key] = value end
      if request.aircraft then request.aircraft = listOf(request.aircraft) end
      request.tab = request.tab or options.tab or "Open"
      useTab(request.tab)
      requests[request.id] = request
    end

    -----------------------------------------------------------------------
    -- What the window needs
    -----------------------------------------------------------------------
    local function threatOf(task)
      if task.threat then return task.threat end
      local first, worst, air = task.objects and task.objects[1], nil, false
      if first and Object.getCategory(first) == Object.Category.UNIT and not first:isActive() then return "-" end      -- not activated yet
      for _, object in ipairs(task.objects or {}) do
        local ok, category = pcall(function() return object:getDesc().category end)
        if ok and Object.getCategory(object) == Object.Category.UNIT and object:getCoalition() ~= board.side then
          worst = math.max(worst or 0, levelFor(object))
          air = air or category == Unit.Category.AIRPLANE or category == Unit.Category.HELICOPTER
        end
      end
      if air or worst == 2 then task.threat = WORDS[worst]       -- no need to look around
      elseif task.where and not (first == nil and task.waiting) then
        local near = threatNear(task.where, board.side)
        -- The answer may be from just before this group appeared, so its own units always count
        task.threat = near and (worst == 1 and near == "Low" and "Medium" or near) or nil
      end
      return task.threat or "-"
    end

    function system.tasks(player)
      local list = {}
      for _, task in ipairs(board:tasks()) do
        local names, details, distance = namesOf(task), {}, ""
        local limit = limitOf(task)
        if #task.name > 38 then details[1] = task.name end
        if task.details then wrap(task.details, details, #details + 3) end
        if task.where and task.position ~= false then
          distance = milesTo(task.where, player)
          details[#details + 1] = (task.wants and "Bring it to: " .. placeName(task.to) .. "   " or "Target: ") .. degreesOf(task.where)
        end
        local have, need = 0, 0
        if task.wants then
          local parts = {}
          for i, want in ipairs(task.wants) do
            local most = want.need or 1
            have, need, parts[i] = have + math.min(want.have, most), need + most, want.name .. " " .. math.min(want.have, most) .. " of " .. most
          end
          wrap("Delivered: " .. table.concat(parts, ", "), details, #details + 2)
        end
        local facts = {}
        if (task.total or 0) > 0 then facts[1] = "Targets left: " .. task.left .. " of " .. task.total end
        if task.ends then facts[#facts + 1] = "Time left: " .. math.max(1, math.ceil((task.ends - timer.getTime()) / 60)) .. " min" end
        if #facts > 0 then details[#details + 1] = table.concat(facts, "     ") end
        details[#details + 1] = "Pilots: " .. (#names > 0 and table.concat(names, ", ") or "nobody yet") .. (limit and "     Room for " .. math.max(0, limit - #names) .. " more" or "")
        list[#list + 1] = {
          id = tostring(task.id), tab = task.tab, name = task.name, short = task.short, raw = task, count = #names, details = details, status = #names > 0 and "Active" or "Open",
          threat = threatOf(task), targets = task.wants and have .. "/" .. need or (task.total or 0) > 0 and tostring(task.left) or "-", pilots = limit and #names .. "/" .. limit or tostring(#names),
          distance = distance, mine = signedUp[player.id] == task, actions = task.actions,
        }
      end
      return list
    end

    local function joinProblem(player, task)
      if signedUp[player.id] then return "Leave your current task first." end
      if limitOf(task) and #namesOf(task) >= limitOf(task) then return "This task is full." end
      return aircraftProblem(task.aircraft, player) or canProblem("task '" .. task.name .. "'", task.can, person(player), task)
    end

    function system.check(player, does, line, action)
      local task = line.raw
      if not task:isOpen() then return false, "This task has ended." end
      if does == "join" then
        local why = joinProblem(player, task)
        return why == nil, why
      end
      if signedUp[player.id] ~= task then return false, "You are no longer on this task." end
      local why = action and canProblem("task '" .. task.name .. "', button '" .. action.name .. "'", action.can, person(player), task)
      return not why, why or nil
    end

    local function putOn(player, task)
      signedUp[player.id], task.crew[player.id] = task, { id = player.id, name = player.name, side = player.side }
      if task.onJoin then own("task '" .. task.name .. "', 'onJoin'", task.onJoin, person(player), task) end
    end
    local function takeOff(player)
      local task = signedUp[player.id]
      if not task then return end
      signedUp[player.id], task.crew[player.id] = nil, nil
      if task.onLeave then own("task '" .. task.name .. "', 'onLeave'", task.onLeave, person(player), task) end
    end
    CommsUI.onPlayerLeft(takeOff)

    function system.join(player, line) putOn(player, line.raw) return true, "You joined " .. line.name .. "." end
    function system.leave(player, line) takeOff(player) return true, "You left " .. line.name .. "." end
    function system.act(player, line, action)
      local result, text, broken = own("task '" .. line.name .. "', button '" .. action.name .. "'", action.run, person(player), line.raw)
      if result == false or broken then return false, text end
      if type(result) == "string" and line.raw.wants and READY[action.short and action.short:lower()] then result = result:gsub("the target", "the drop-off point"):gsub("The target", "The drop-off point") end
      return true, type(result) == "string" and result or "Done."
    end

    local function requestProblem(player, request)
      if request.join ~= false and signedUp[player.id] then return "Leave your current task first." end
      local open = 0
      for task in pairs(request.made) do if task:isOpen() then open = open + 1 else request.made[task] = nil end end
      if open >= (request.most or 3) then return "There are enough of these already. Join one of them, or wait until one has ended." end
      local wait = request.next - timer.getTime()
      -- By name, because the number of a player changes when they connect again
      local own = (request.asked[player.name] or 0) - timer.getTime()
      if own > math.max(wait, 0) then return own > 90 and "You asked for this not long ago. You can ask again in " .. math.ceil(own / 60) .. " minutes." or "You asked for this not long ago. You can ask again in " .. math.ceil(own / 10) * 10 .. " seconds." end
      if wait > 0 then return "Somebody asked for this just now. Try again in " .. math.ceil(wait / 10) * 10 .. " seconds." end
      return aircraftProblem(request.aircraft, player) or canProblem("request '" .. request.name .. "'", request.can, person(player))
    end

    function system.lines(player)
      local lines = {}
      for i, request in ipairs(requests) do
        local details = {}
        if request.details then wrap(request.details, details, 5) end
        lines[i] = { tab = request.tab, id = "ask:" .. request.id, name = request.name, short = request.short, status = "Request", button = "Request", details = details, request = request, off = requestProblem(player, request) }
      end
      return lines
    end

    function system.use(player, line)
      local request = line.request
      local made, why, broken = own("request '" .. request.name .. "', 'create'", request.create, person(player))
      if type(made) ~= "table" then request.next = math.max(request.next, timer.getTime() + 5) end      -- so that nobody can keep the server busy with this
      if broken then return false, why end
      if type(made) == "table" and getmetatable(made) ~= Task then made = board:add(made) end
      if type(made) ~= "table" or not made:isOpen() then return false, tostring(why or "There is no such task right now.") end
      local now = timer.getTime()
      for name, time in pairs(request.asked) do if time < now then request.asked[name] = nil end end
      request.made[made], request.next, request.asked[player.name] = true, now + (request.wait or 30), now + (request.playerWait or 300)
      made.idle, made.lastCrew = request.idle or 10, now
      if request.join == false then return true, made.name .. " is now open." end
      if joinProblem(player, made) then return true, made.name .. " is now open, but you cannot join it yourself." end
      putOn(player, made)
      return true, "You are on " .. made.name .. "."
    end

    local function watch(_, time)
      for _, task in ipairs(board:tasks()) do
        local ok, problem = pcall(count, task)
        if not ok then once("PROBLEM in board '" .. board.name .. "', task '" .. task.name .. "': " .. tostring(problem))
        elseif task:isOpen() then
          local destroyed = task.total and task.total > 0 and task.left == 0 and not task.waiting
          if task.auto ~= false and (task.wants and supplied(task) and (destroyed or (task.total or 0) == 0) or not task.wants and destroyed) then task:success(task.wants and "Everything has arrived." or nil)
          elseif task.ends and time >= task.ends then task:fail("Out of time.")
          elseif next(task.crew) then task.lastCrew = time
          elseif task.idle and task.idle > 0 and time - task.lastCrew >= task.idle * 60 then task:cancel("Nobody was on it.") end
        end
      end
      return time + 2
    end
    timer.scheduleFunction(watch, nil, timer.getTime() + 2)

    connect(system)
    return board
  end
end
