-- Tells others when cargo goes on or off an aircraft. It looks at what each aircraft carries every two seconds, so it
-- does not matter how that happened: this window, CTLD's radio menu or DCS's own cargo screen.
-- fn(event) gets { what = "loaded" or "unloaded", player, unit, cargo, name, troops, at, loads }. "loads" has one entry for
-- each crate or group of troops, with from = where it came on board. wanted(side) may return false to save the work.
do
  local report, once, try, forPlayer = Tools.report, Tools.once, Cargo.try, Cargo.forPlayer
  local listeners, aircraft = {}, {}

  local function tell(event)
    for _, one in ipairs(listeners) do
      if not one.wanted or one.wanted(event.player.side) then
        local ok, problem = pcall(one.fn, event)
        if not ok then once("PROBLEM in a function for CommsUI.cargo.listen: " .. tostring(problem)) end
      end
    end
  end

  local function lookAt(player, seenNow)
    local unit, name = player.unit, player.unit:getName()
    local at = unit:getPoint()
    local known = aircraft[name]
    if not known or known.object ~= unit.id_ or known.pilot ~= player.name then known = { object = unit.id_, pilot = player.name, holds = {}, waiting = {}, new = true }; aircraft[name] = known end
    seenNow[name] = true
    -- What left the aircraft at the last look counts now that the aircraft still exists. After a crash it does not
    local waiting = known.waiting
    known.waiting = {}
    for _, event in ipairs(waiting) do tell(event) end
    for _, handler in ipairs(forPlayer(player)) do
      local items = try(handler, "onBoard", player)
      if type(items) == "table" then
        local holds, carried = known.holds[handler.number] or {}, {}
        for _, item in ipairs(items) do
          local key = tostring(item.key or item.name)
          local entry = carried[key] or { count = 0, name = item.plain or item.name, troops = item.troops == true }
          entry.count = entry.count + (tonumber(item.count) or tonumber(item.amount) or 1)
          carried[key] = entry
        end
        for key, old in pairs(holds) do if not carried[key] then carried[key] = { count = 0, name = old.name, troops = old.troops } end end
        for key, entry in pairs(carried) do
          local loads = holds[key] and holds[key].loads or {}
          local before, moved = #loads, {}
          local height = at.y - land.getHeight({ x = at.x, y = at.z })
          local event = { player = { id = player.id, name = player.name, side = player.side, unit = unit }, unit = unit, cargo = key, name = entry.name, troops = entry.troops,
            at = { x = at.x, z = at.z }, height = height, loads = moved }
          while #loads < entry.count and #loads < 200 do loads[#loads + 1] = { from = event.at }; moved[#moved + 1] = loads[#loads] end
          while #loads > entry.count do moved[#moved + 1] = table.remove(loads) end
          if #moved > 0 and not known.new then
            event.what = entry.count > before and "loaded" or "unloaded"
            if event.what == "loaded" then tell(event) else known.waiting[#known.waiting + 1] = event end
          end
          entry.loads = loads
        end
        for key, entry in pairs(carried) do if entry.count == 0 then carried[key] = nil end end
        known.holds[handler.number] = carried
      end
    end
    known.new = nil
  end

  local function lookAtAll()
    local seenNow = {}
    for _, side in ipairs({ coalition.side.RED, coalition.side.BLUE }) do
      local wanted = false
      for _, one in ipairs(listeners) do wanted = wanted or not one.wanted or one.wanted(side) end
      for _, unit in pairs(wanted and coalition.getPlayers(side) or {}) do
        local name = unit:isExist() and unit:getLife() >= 1 and unit:getPlayerName()
        if name then
          local ok, problem = pcall(lookAt, { id = CommsUI.idOf(name, side), name = name, side = side, unit = unit }, seenNow)
          if not ok then once("PROBLEM while following cargo: " .. tostring(problem)); seenNow[unit:getName()] = true end
        end
      end
    end
    for name in pairs(aircraft) do if not seenNow[name] then aircraft[name] = nil end end
  end

  function CommsUI.cargo.listen(fn, wanted)
    if type(fn) ~= "function" then return report("PROBLEM: CommsUI.cargo.listen needs a function") end
    listeners[#listeners + 1] = { fn = fn, wanted = wanted }
    if #listeners == 1 then timer.scheduleFunction(function(_, time) lookAtAll() return time + 2 end, nil, timer.getTime() + 2) end
  end
end
