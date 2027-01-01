-- Targets, drop-off points, and free ground for new groups.
do
  local once = Tools.once

  -- One target: the name of a group, unit, static or zone, or a position { x =, z = }. Returns its live objects,
  -- its place, and false when it can only be a place
  local function resolve(target)
    if type(target) == "table" then return {}, { x = target.x, z = target.z or target.y }, false end
    local group = Group.getByName(target)
    if group then
      local alive = {}
      for _, unit in ipairs(group:isExist() and group:getUnits() or {}) do if unit:isExist() and unit:getLife() >= 1 then alive[#alive + 1] = unit end end
      return alive, nil, true
    end
    local one = Unit.getByName(target) or StaticObject.getByName(target)
    if one then return one:isExist() and one:getLife() >= 1 and { one } or {}, nil, true end
    local zone = trigger.misc.getZone(target)
    if zone and zone.point then return {}, { x = zone.point.x, z = zone.point.z }, false end
    return nil
  end

  -- Where cargo must go: a zone, an airfield, a ship, or anything a task can have as its target. Returns the place and the distance that counts
  local function destination(to, within)
    if type(to) == "string" then
      local zone = trigger.misc.getZone(to)
      if zone and zone.point then return { x = zone.point.x, z = zone.point.z }, within or zone.radius end
      local base = Airbase.getByName(to)
      if base then local at = base:getPoint() return { x = at.x, z = at.z }, within or base:getDesc().category == Airbase.Category.AIRDROME and 2500 or 300 end
    end
    local alive, place = resolve(to)
    if alive and alive[1] then local at = alive[1]:getPoint(); place = { x = at.x, z = at.z } end
    return place, within or 300
  end
  local function placeName(to) return type(to) == "string" and to or "the marked place" end

  -- Ready-made requests place a copy of a Mission Editor group at a free spot in a trigger zone.
  -- The original is a group with "Late activation". It never appears itself, so it costs nothing.
  local BIG, CLEAR, APART = 12, 5556, 500             -- units in a group, metres to players, metres to other copies
  local lastCopy, copies = 0, {}

  local function templateOf(name)
    for sideName, side in pairs(env.mission and env.mission.coalition or {}) do
      for _, country in ipairs(type(side) == "table" and side.country or {}) do
        for _, kind in ipairs({ "vehicle", "ship", "plane", "helicopter", "static" }) do
          for _, group in pairs(country[kind] and country[kind].group or {}) do
            if group.name == name or env.getValueDictByKey and type(group.name) == "string" and env.getValueDictByKey(group.name) == name then
              return { name = name, group = group, country = country.id, kind = kind, side = sideName == "red" and coalition.side.RED or sideName == "blue" and coalition.side.BLUE or 0 }
            end
          end
        end
      end
    end
  end

  local function onLand(x, z)
    local kind = land.getSurfaceType({ x = x, y = z })
    if kind ~= land.SurfaceType.LAND and kind ~= land.SurfaceType.ROAD then return false end
    local height = land.getHeight({ x = x, y = z })
    for _, step in ipairs({ { 15, 0 }, { -15, 0 }, { 0, 15 }, { 0, -15 } }) do
      if math.abs(land.getHeight({ x = x + step[1], y = z + step[2] }) - height) > 4 then return false end      -- too steep
    end
    return true
  end

  -- Trees and buildings. DCS can say whether there is a free patch near a point (Disposition). This is not in ED's
  -- documentation, so when it is missing or fails, every place counts as free. A small question is cheap (about
  -- 0.4 ms) and always gives the same answer. A large one takes about 12 ms, so it is only used once, as a last resort.
  local NEAR, PATCH, HOUSE = 20, 5, 15                -- metres: look this far, for a free patch this wide, and this far from buildings
  local function ask(x, z, radius, patch, most)
    if type(Disposition) ~= "table" and type(Disposition) ~= "userdata" then once("Note: this DCS has no Disposition, so trees are not avoided") return nil end
    local ok, spots = pcall(function() return Disposition.getSimpleZones({ x = x, y = land.getHeight({ x = x, y = z }), z = z }, radius, patch, most) end)
    if not ok or type(spots) ~= "table" then once("Note: DCS could not look for free ground, so trees are not avoided: " .. tostring(spots)) return nil end
    return spots
  end
  local function noTrees(x, z)
    local spots = ask(x, z, NEAR, PATCH, 10)
    return spots == nil or #spots > 0
  end
  -- True when no building is close to any of these places. One search for the whole group
  local function noBuildings(units)
    local x, z, far, free = 0, 0, 0, true
    for _, unit in ipairs(units) do x, z = x + unit.x / #units, z + unit.z / #units end
    for _, unit in ipairs(units) do far = math.max(far, math.sqrt((unit.x - x) ^ 2 + (unit.z - z) ^ 2)) end
    local ok, why = pcall(world.searchObjects, Object.Category.SCENERY, { id = world.VolumeType.SPHERE, params = { point = { x = x, y = land.getHeight({ x = x, y = z }), z = z }, radius = far + HOUSE } }, function(thing)
      pcall(function()
        local at = thing:getPoint()
        for _, unit in ipairs(units) do if (at.x - unit.x) ^ 2 + (at.z - unit.z) ^ 2 < HOUSE ^ 2 then free = false end end
      end)
      return free
    end)
    if not ok then once("Note: DCS could not look for buildings: " .. tostring(why)) end
    return free
  end
  local function open(units)
    if not noBuildings(units) then return false end
    for _, unit in ipairs(units) do if not noTrees(unit.x, unit.z) then return false end end
    return true
  end

  -- Where each unit would stand, turned by an angle around the place. Nil when one of them cannot stand there
  local function standing(template, x, z, turn)
    local units, first = {}, template.group.units[1]
    for i, unit in ipairs(template.group.units) do
      local dx, dz = unit.x - first.x, unit.y - first.y
      local ux, uz = x + dx * math.cos(turn) - dz * math.sin(turn), z + dx * math.sin(turn) + dz * math.cos(turn)
      if not onLand(ux, uz) then return nil end
      units[i] = { x = ux, z = uz, heading = ((unit.heading or 0) + turn) % (2 * math.pi) }
    end
    return units
  end

  -- Spreads the units loosely around the place, facing roughly the same way. A unit without room gets a few other
  -- places. 'budget.left' is how many more questions about trees may be asked, so a dense forest cannot cost much
  local SPACE = 20                                    -- metres between two units, at least
  local function spreadOf(template) return 15 + 25 * math.sqrt(#template.group.units) end
  local function scattered(template, x, z, turn, budget, limit)
    local units, spread = {}, math.min(spreadOf(template), limit)
    for i, unit in ipairs(template.group.units) do
      for _ = 1, i == 1 and 1 or 12 do
        local angle, away = math.random() * 2 * math.pi, i == 1 and 0 or math.sqrt(math.random()) * spread
        local ux, uz, room = x + away * math.cos(angle), z + away * math.sin(angle), true
        for _, other in ipairs(units) do if (other.x - ux) ^ 2 + (other.z - uz) ^ 2 < SPACE ^ 2 then room = false end end
        if room and onLand(ux, uz) then
          if budget.left <= 0 then return nil end
          budget.left = budget.left - 1
          if noTrees(ux, uz) then units[i] = { x = ux, z = uz, heading = (turn + (math.random() - 0.5) * math.pi / 2) % (2 * math.pi) } break end
        end
      end
      if not units[i] then return nil end
    end
    return units
  end

  local function crowded(x, z)
    for _, side in ipairs({ coalition.side.RED, coalition.side.BLUE }) do
      for _, unit in ipairs(coalition.getPlayers(side) or {}) do
        local at = unit:getPoint()
        if (at.x - x) ^ 2 + (at.z - z) ^ 2 < CLEAR ^ 2 then return true end
      end
    end
    for name, at in pairs(copies) do
      if not Group.getByName(name) then copies[name] = nil
      elseif (at.x - x) ^ 2 + (at.z - z) ^ 2 < APART ^ 2 then return true end
    end
    return false
  end

  -- Returns the name of the new group and of its zone, or nil and a reason
  local function placeCopy(templates, zones, keepShape)
    local template, start = templates[math.random(#templates)], math.random(#zones)
    local function put(name, units)
      lastCopy = lastCopy + 1
      local group, copy = template.group, { name = "Request " .. lastCopy, task = "Ground Nothing", units = {}, start_time = 0,
        hidden = template.group.hidden, hiddenOnMFD = template.group.hiddenOnMFD, hiddenOnPlanner = template.group.hiddenOnPlanner }
      for i, unit in ipairs(group.units) do
        local new = {}
        for key, value in pairs(unit) do new[key] = value end
        new.unitId, new.name, new.x, new.y, new.heading = nil, copy.name .. "-" .. i, units[i].x, units[i].z, units[i].heading
        new.coldAtStart = unit.coldAtStart == true     -- off, unless "Cold at start" is ticked in the Mission Editor
        copy.units[i] = new
      end
      -- One waypoint, where it stands. So it does not drive around, and keeps what the first waypoint tells it, such as its alarm state
      local point = group.route and group.route.points and group.route.points[1]
      copy.route = { points = { { x = units[1].x, y = units[1].z, type = "Turning Point", action = "Off Road", speed = 0, task = point and point.task } } }
      if not coalition.addGroup(template.country, Group.Category.GROUND, copy) then return nil, "Something went wrong on the server." end
      copies[copy.name] = { x = units[1].x, z = units[1].z }
      return copy.name, name
    end
    local budget = {}
    local function try(zone, x, z)
      if (x - zone.point.x) ^ 2 + (z - zone.point.z) ^ 2 > zone.radius ^ 2 or crowded(x, z) then return nil end
      local turn = math.random() * 2 * math.pi
      if keepShape then
        local units = standing(template, x, z, turn)
        return units and open(units) and units or nil
      end
      local units = scattered(template, x, z, turn, budget, zone.radius)
      return units and noBuildings(units) and units or nil
    end
    for i = 0, #zones - 1 do
      local name = zones[(start + i - 1) % #zones + 1]
      local zone = trigger.misc.getZone(name)
      budget.left = 30
      for _ = 1, zone and 15 or 0 do
        local angle, away = math.random() * 2 * math.pi, math.sqrt(math.random()) * zone.radius
        local units = try(zone, zone.point.x + away * math.cos(angle), zone.point.z + away * math.sin(angle))
        if units then return put(name, units) end
      end
      -- Hardly any room here: let DCS name some clearings itself, and check those in the same way
      budget.left = 15
      local wide, first = keepShape and 0 or spreadOf(template), template.group.units[1]
      for _, unit in ipairs(keepShape and template.group.units or {}) do wide = math.max(wide, math.sqrt((unit.x - first.x) ^ 2 + (unit.y - first.y) ^ 2)) end
      for _, spot in ipairs(zone and ask(zone.point.x, zone.point.z, zone.radius, math.min(100, wide + 10), 10) or {}) do
        local units = type(spot) == "table" and spot.x and try(zone, spot.x, spot.z or spot.y)
        if units then return put(name, units) end
      end
    end
    return nil, "There is no free place for this right now. Try again later."
  end

  Places.resolve, Places.destination, Places.nameOf = resolve, destination, placeName
  Places.templateOf, Places.placeCopy, Places.BIG = templateOf, placeCopy, BIG
  Places.noTrees = function(place) return noTrees(place.x, place.z) end
  Places.free = function(place) return onLand(place.x, place.z) and open({ place }) end
end
