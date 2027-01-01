-- MOOSE player tasking. MOOSE stays in charge: it creates the tasks, follows their progress and decides when they
-- are done. Its own F10 menu keeps working beside the window.
do
  local report, once, connect, finish, clock = Tools.report, Tools.once, Tasks.connect, Tasks.finish, Tools.clock

  function CommsUI.tasks.moose(my, options)
    options = options or {}
    if type(my) ~= "table" or not PLAYERTASKCONTROLLER then return report("PROBLEM: CommsUI.tasks.moose needs your PLAYERTASKCONTROLLER object, and MOOSE must be loaded first") end
    local version, lost = tostring(my.version or PLAYERTASKCONTROLLER.version), {}
    for _, name in ipairs({ "_JoinTask", "_AbortTask", "_MarkTask", "_SmokeTask", "_FlareTask", "_IlluminateTask", "_CheckTaskQueue", "CanJoinTask" }) do
      if type(my[name]) ~= "function" then lost[#lost + 1] = name end
    end
    for _, name in ipairs({ "TaskQueue", "TasksPerPlayer", "ClientSet" }) do if type(my[name]) ~= "table" then lost[#lost + 1] = name end end
    if #lost > 0 then return report("PROBLEM: MOOSE player tasking " .. version .. " is not supported. It has no " .. table.concat(lost, ", ")) end
    report("MOOSE player tasking version " .. version)

    local system = { name = "MOOSE " .. tostring(my.MenuName or my.Name), side = my.Coalition }
    local closing = {}                                -- ended tasks that still hold their pilots
    local known = {}                                  -- tasks that have not ended yet, by number

    -- The MOOSE client, but only when this tasking is meant for it
    local function who(player)
      local client = player.unit and CLIENT:FindByName(player.unit:getName(), nil, true)
      if not client or not my.ClientSet:IsIncludeObject(client) then return nil end
      return client, client:GetGroup(), client:GetPlayerName()
    end

    local function current(playerName) return my.TasksPerPlayer:HasUniqueID(playerName) and my.TasksPerPlayer:ReadByID(playerName) or nil end
    local function result(task) return task.FinalState ~= "none" and task.FinalState or nil end      -- MOOSE starts with "none"
    local function ended(task) return result(task) ~= nil or task:IsDone() end
    local function nameOf(task)
      local own = task.Target:GetName()
      return string.format("%s %03d%s", tostring(task.Type), task.PlayerTaskNr, own ~= "Unknown" and ": " .. own or "")
    end
    local function threatWord(level) return level > 7 and "High" or level > 3 and "Medium" or "Low" end
    local function pilots(task)
      local names = {}
      for _, name in ipairs((task:GetClients())) do names[#names + 1] = tostring(name) end
      return names
    end
    local function isAir(task) return my.Type == PLAYERTASKCONTROLLER.Type.A2A or task.Type == AUFTRAG.Type.INTERCEPT end

    local function describe(task, client, playerName)
      local target, names = task.Target, pilots(task)
      local place, left, first = target:GetCoordinate(), target:CountTargets() or 0, target.N0 or 0
      local settings = _DATABASE:GetPlayerSettings(playerName) or _SETTINGS
      local metric, level = settings:IsMetric(), target:GetThreatLevelMax() or 0
      local open = task.ShowThreatDetails ~= false     -- the mission maker may want to hide these
      local details, distance = {}, ""
      if place then
        local metres = client:GetCoordinate():Get2DDistance(place)
        distance = metric and string.format("%.0f km", metres / 1000) or string.format("%.0f nm", metres / 1852)
        details[1] = "Target: " .. (isAir(task) and place:ToStringA2A(client, nil, my.ShowMagnetic) or place:ToStringA2G(client, nil, my.ShowMagnetic))
        if not isAir(task) then
          local height = place:GetLandHeight() or 0
          details[2] = place:ToStringLLDDM():gsub("^LL DDM%s*", "Lat/Long: ") .. "     Elevation: " .. (metric and string.format("%.0f m", height) or string.format("%.0f ft", height * 3.28084))
        end
      end
      if open then details[#details + 1] = string.format("Threat: %s (%d of 10)     Targets left: %d%s", threatWord(level), level, left, first >= left and first > 0 and " of " .. first or "") end
      if options.limit then details[#details + 1] = "Room for " .. math.max(0, options.limit - #names) .. " more pilot(s)" end
      details[#details + 1] = "Pilots: " .. (#names > 0 and table.concat(names, ", ") or "nobody yet")
      if task:HasFreetext() then details[#details + 1] = "Briefing: " .. tostring(task:GetFreetext()):gsub("%s+", " ") end
      return {
        id = tostring(task.PlayerTaskNr), name = nameOf(task), raw = task, count = #names, details = details, level = level,
        status = #names > 0 and "Active" or "Open", threat = open and threatWord(level) or "-", targets = open and tostring(left) or "-",
        pilots = options.limit and #names .. "/" .. options.limit or tostring(#names), distance = distance, mine = current(playerName) == task,
      }
    end

    function system.tasks(player)
      local client, _, playerName = who(player)
      local list = {}
      if not client then return list end
      for _, task in pairs(my.TaskQueue:GetDataTable()) do
        if not ended(task) then
          local one = describe(task, client, playerName)
          if one.mine then
            one.actions = { { id = "mark", name = "Mark the target on the F10 map", button = "Mark" } }
            if not isAir(task) and my.noflaresmokemenu ~= true then
              one.actions[2] = { id = "smoke", name = "Put smoke on the target", button = "Smoke" }
              one.actions[3] = { id = "flare", name = "Fire a flare over the target", button = "Flare" }
              if my.illumenu then one.actions[4] = { id = "light", name = "Light up the target area", button = "Light" } end
            end
            if one.count == 1 then
              local again = task.Repeat and task.repeats < task.RepeatNo
              one.leaveQuestion = "You are the only pilot. If you leave, the task fails" .. (again and " and is offered again." or " and is closed.") .. " Leave it?"
            end
          end
          list[#list + 1] = one
        end
      end
      table.sort(list, function(a, b) if a.level ~= b.level then return a.level > b.level end return a.raw.PlayerTaskNr < b.raw.PlayerTaskNr end)
      return list
    end

    function system.check(player, does, task, action)
      local client, group, playerName = who(player)
      if not client then return false, "This tasking is not for your aircraft." end
      if ended(task.raw) then return false, "This task has ended." end
      if does == "join" then
        local now = current(playerName)
        local held = now and ended(now)
        for _, one in pairs(closing) do held = held or one.names[playerName] end
        if held then return false, "Your last task is being closed. Try again in a moment." end
        if now then return false, "Leave your current task first." end
        if options.limit and task.count >= options.limit then return false, "This task is full." end
        if not my:CanJoinTask(task.raw, group, client) or not task.raw:CanJoinTask(group, client) then return false, "This mission does not let you join this task." end
      else
        if current(playerName) ~= task.raw then return false, "You are no longer on this task." end
        if action and action.id == "smoke" then
          if task.raw.CanSmoke == false then return false, "This task does not allow smoke." end
          if timer.getAbsTime() - (task.raw.lastsmoketime or 0) <= 299 then return false, "There is smoke already. It can be renewed after five minutes." end
        end
      end
      return true
    end

    function system.join(player, task)
      local client, group, playerName = who(player)
      my:_JoinTask(task.raw, false, group, client)
      if current(playerName) ~= task.raw then return false, "MOOSE did not accept this. See its message at the top right." end
      return true, "You joined " .. task.name .. "."
    end

    function system.leave(player, task)
      local client, group, playerName = who(player)
      my:_AbortTask(group, client)
      if current(playerName) then return false, "MOOSE did not accept this. See its message at the top right." end
      return true, "You left " .. task.name .. "."
    end

    function system.act(player, task, action)
      local client, group = who(player)
      if action.id == "mark" then
        my:_MarkTask(group, client)
        if not task.raw.TargetMarker then return false, "The target could not be marked." end
        return true, "The target is marked on the F10 map for your side."
      elseif action.id == "smoke" then
        local before = task.raw.lastsmoketime
        my:_SmokeTask(group, client)
        if task.raw.lastsmoketime == before then return false, "No smoke this time." end
        return true, "Red smoke is on the target."
      elseif action.id == "flare" then my:_FlareTask(group, client) return true, "A flare is over the target."
      end
      my:_IlluminateTask(group, client)
      return true, "The target area is lit."
    end

    -- MOOSE forgets a task soon after it ends, so we look often and keep the result. This only
    -- reads, so a mission maker's own functions for "task done" and so on are left alone.
    local function watch(_, time)
      local ok, problem = pcall(function()
        for _, task in pairs(my.TaskQueue:GetDataTable()) do
          if not known[task.PlayerTaskNr] and not ended(task) then known[task.PlayerTaskNr] = { task = task, name = nameOf(task), pilots = {} } end
        end
        for number, one in pairs(known) do
          local names = pilots(one.task)
          if ended(one.task) then
            known[number] = nil
            if #names > 0 then
              closing[number] = { task = one.task, names = {}, tries = 0 }
              for _, name in ipairs(names) do closing[number].names[name] = true end
            end
            if #names == 0 then names = one.pilots end
            finish(system, tostring(number), one.name, result(one.task) or "Finished", tostring(#names),
              { "Ended at " .. clock() .. " mission time", "Pilots: " .. (#names > 0 and table.concat(names, ", ") or "nobody") })
          else one.pilots = names end
        end
        -- MOOSE lets the pilots of an ended task go only when it cleans up, every 30 seconds. We ask it to do
        -- that sooner, once it is ready to forget the task (5 seconds). Until then these pilots cannot join
        -- another task here, because MOOSE's clean-up would also take them off the new one.
        for number, one in pairs(closing) do
          if one.task:GetState() == "Stopped" and timer.getAbsTime() - one.task.timestamp > 5 then
            my:_CheckTaskQueue()
            one.tries = one.tries + 1
            local waiting = false
            for _, task in pairs(my.TaskQueue:GetDataTable()) do if task == one.task then waiting = true end end
            if not waiting then closing[number] = nil
            elseif one.tries >= 10 then closing[number] = nil; once("PROBLEM: MOOSE did not clean up an ended task") end
          end
        end
      end)
      if not ok then once("PROBLEM while watching " .. system.name .. ": " .. tostring(problem)) end
      return time + 1
    end
    timer.scheduleFunction(watch, nil, timer.getTime() + 1)

    connect(system)
  end
end
