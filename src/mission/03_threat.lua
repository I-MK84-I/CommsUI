-- Threat: the strongest enemy unit on the ground or at sea near a place. Made to cost the server little:
-- each mission is rated once, the first time a player has the window open, and keeps that rating until it ends.
-- It looks at one place at a time, and stops at the first unit that makes the threat high. Missions close
-- together that need a rating within the same minute share one answer.
do
  local once = Tools.once
  local AREA, AGAIN, PAUSE, SAME = 18520, 60, 0.5, 2000        -- metres (10 nm), seconds, seconds between two places, metres
  local WORDS = { [0] = "Low", "Medium", "High" }
  local levelOf, areas, waiting, looking, first, last = {}, {}, {}, false, 1, 0

  -- Every type of unit is judged once, and then remembered: 0 low, 1 medium, 2 high
  local function levelFor(unit)
    local kind = unit:getTypeName()
    if not levelOf[kind] then
      local has = unit:getDesc().attributes or {}
      local function is(...)
        for _, name in ipairs({ ... }) do if has[name] then return true end end
        return false
      end
      if is("LR SAM", "MR SAM", "Aircraft Carriers", "Destroyers", "Fighters", "Multirole fighters", "Interceptors", "Battleplanes", "Battle airplanes") or is("SR SAM") and not is("IR Guided SAM") then levelOf[kind] = 2
      elseif is("SR SAM", "MANPADS", "AAA", "Modern Tanks", "Frigates", "Cruisers", "Attack helicopters", "Strategic bombers", "Bombers", "UAVs") or is("Tanks", "IFV") and is("ATGM") then levelOf[kind] = 1
      else levelOf[kind] = 0 end
    end
    return levelOf[kind]
  end

  local function look()
    local area = waiting[first]
    if not area then                                   -- nothing to do: forget old places, and let the timer end
      local now = timer.getTime()
      for key, old in pairs(areas) do if now - old.asked > 600 then areas[key] = nil end end
      waiting, first, last, looking = {}, 1, 0, false
      return nil
    end
    waiting[first], first = nil, first + 1
    local worst = 0
    local ok, why = pcall(world.searchObjects, Object.Category.UNIT, { id = world.VolumeType.SPHERE, params = { point = { x = area.x, y = land.getHeight({ x = area.x, y = area.z }), z = area.z }, radius = AREA } }, function(unit)
      local fine, level = pcall(function()
        if unit:getCoalition() ~= area.enemy or not unit:isActive() then return 0 end
        local category = unit:getDesc().category
        return (category == Unit.Category.GROUND_UNIT or category == Unit.Category.SHIP) and levelFor(unit) or 0
      end)
      if fine and level > worst then worst = level end
      return worst < 2                                -- false ends the search
    end)
    if ok then area.word = WORDS[worst] else once("PROBLEM: could not look for threats: " .. tostring(why)) end
    area.queued, area.next = false, timer.getTime() + AGAIN      -- also after a problem, so that it is not tried all the time
    return timer.getTime() + PAUSE
  end

  -- The answer for a place, or nil while there is no recent one. Then it asks for one
  local function threatNear(place, side)
    local enemy = side == coalition.side.RED and coalition.side.BLUE or coalition.side.RED
    local key = enemy .. ":" .. math.floor(place.x / SAME) .. ":" .. math.floor(place.z / SAME)
    local area = areas[key]
    if not area then
      area = { x = place.x, z = place.z, enemy = enemy, next = 0 }
      areas[key] = area
    end
    local now = timer.getTime()
    area.asked = now
    if not area.queued and now >= area.next then
      area.x, area.z, area.queued = place.x, place.z, true
      last = last + 1
      waiting[last] = area
      if not looking then
        looking = true
        timer.scheduleFunction(look, nil, now + 0.1)
      end
    end
    return now < area.next and area.word or nil
  end

  Threat.near, Threat.ofUnit, Threat.WORDS, Threat.AGAIN = threatNear, levelFor, WORDS, AGAIN
end
