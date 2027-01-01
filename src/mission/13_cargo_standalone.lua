-- The standalone CTLD script. It loads every crate close by, and drops all of them.
do
  local report, once, add = Tools.report, Tools.once, Cargo.add
  local remember, kilos, missing, count, group, SEE_MESSAGE = Cargo.remember, Cargo.kilos, Cargo.missing, Cargo.count, Cargo.group, Cargo.SEE_MESSAGE

  function CommsUI.cargo.standalone(name)
    if type(ctld) ~= "table" then return report("PROBLEM: CommsUI.cargo.standalone needs the CTLD script to be loaded first") end
    local version = tostring(ctld.Version)
    local lost = missing(ctld, { "loadTroopsFromZone", "unloadTroops", "spawnCrate", "loadNearbyCrate", "dropSlingCrate", "unpackCrates", "getCratesAndDistance",
      "inPickupZone", "inLogisticsZone", "getAATemplate", "farEnoughFromLogisticZone", "inAir", "troopsOnboard", "getUnitActions", "getTransportLimit", "isJTACUnitType",
      "safeToFastRope", "heightDiff" })
    if lost then return report("PROBLEM: standalone CTLD " .. version .. " is not supported. It has no " .. lost) end
    report("Standalone CTLD version " .. version)

    local LOAD_REACH, BUILD_REACH, SET_REACH = 50, 200, 300      -- the distances CTLD uses, in metres
    local handler = { name = name or "CTLD" }

    local function able(unit) return ctld.getUnitActions(unit:getTypeName()) end
    local function setUp(unit) return ctld.addedTo and ctld.addedTo[tostring(unit:getGroup():getID())] ~= nil end
    local function crates(unit) return (ctld.inTransitSlingLoadCrates or {})[unit:getName()] or {} end
    local function troops(unit) local all = (ctld.inTransitTroops or {})[unit:getName()] return all and all.troops and all.troops.units and #all.troops.units > 0 and all.troops end
    local function room(unit) return (ctld.internalCargoLimits or {})[unit:getTypeName()] or 1 end
    local function onGround(unit) return count(unit:getCoalition() == 1 and ctld.spawnedCratesRED or ctld.spawnedCratesBLUE) end
    -- The crates close by, and how many there are of each kind for a set
    local function near(unit)
      return remember("near" .. handler.number, unit, function()
        local list, kinds = {}, {}
        for _, crate in pairs(ctld.getCratesAndDistance(unit)) do
          if crate.dist < BUILD_REACH then list[#list + 1] = crate end
          local kind = tostring(crate.details.unit)
          if crate.dist < SET_REACH then kinds[kind] = (kinds[kind] or 0) + 1 end
        end
        table.sort(list, function(a, b) return a.dist < b.dist end)
        return list, kinds
      end)
    end

    function handler.available(player)
      local unit, list = player.unit, {}
      if not setUp(unit) then return list end
      local can, side = able(unit), unit:getCoalition()
      if can.troops then
        local zone = ctld.inPickupZone(unit)
        local left = zone.inZone and zone.limit >= 0 and zone.limit < 5000 and zone.limit .. " groups left in this zone" or nil
        for index, squad in ipairs(ctld.loadableGroups) do
          if (not squad.side or squad.side == side) and squad.total <= ctld.getTransportLimit(unit:getTypeName()) then
            local men = 0
            for _, kind in ipairs({ "inf", "mg", "at", "aa", "mortar", "jtac" }) do men = men + (tonumber(squad[kind]) or 0) end
            list[#list + 1] = { id = "T" .. index, name = squad.name, type = "Troops", troops = true, raw = squad, amount = men .. (men == 1 and " man" or " men"), note = left }
          end
        end
      end
      if can.crates and ctld.enableCrates then
        local menus = {}
        for menu in pairs(ctld.spawnableCrates) do menus[#menus + 1] = menu end
        table.sort(menus)
        for _, menu in ipairs(menus) do
          for _, crate in ipairs(ctld.spawnableCrates[menu]) do
            local allowed = not crate.multiple or ctld.enableAllCrates
            if crate.unit and ctld.isJTACUnitType(crate.unit) and not ctld.JTAC_dropEnabled then allowed = false end
            if allowed and (not crate.side or crate.side == side) then
              local needs = crate.multiple and #crate.multiple or crate.cratesRequired or 1
              list[#list + 1] = { id = "C" .. tostring(crate.weight), name = crate.desc, type = menu, raw = crate, weight = crate.weight, each = needs > 1 and not crate.multiple,
                button = "Request", amount = needs .. (needs == 1 and " crate" or " crates") }
            end
          end
        end
      end
      return list
    end

    function handler.nearby(player)
      local unit, list = player.unit, {}
      if not setUp(unit) then return list end
      local found, kinds = near(unit)
      local names, groups = group(found, function(crate) return crate.details.desc or "FOB crate" end)
      for _, name in ipairs(names) do
        local close = 0
        for _, crate in ipairs(groups[name]) do if crate.dist < LOAD_REACH then close = close + 1 end end
        local first = groups[name][1].details
        list[#list + 1] = { id = name, name = name, type = "On the ground", weight = first.weight, each = true, close = close, button = "Load all",
          amount = #groups[name] .. " of " .. (first.cratesRequired or 1), note = "Load takes every crate within " .. LOAD_REACH .. " m that fits" }
      end
      if found[1] then
        -- CTLD builds what the closest crate is for. A set of the same crates must be complete. Bases (FOB) and SAM
        -- systems of different parts have rules of their own, so there CTLD decides
        local first = found[1].details
        local here = kinds[tostring(first.unit)] or 0
        local short = not tostring(first.unit):find("^FOB") and not ctld.getAATemplate(first.unit) and here < (first.cratesRequired or 1)
        list[#list + 1] = { id = "build", action = "build", name = "Build", type = "The closest crate", note = "builds " .. (first.desc or "a FOB"),
          short = short and "Needs " .. first.cratesRequired .. " crates. " .. (here == 1 and "There is 1 here." or "There are " .. here .. " here.") or nil }
      end
      return list
    end

    function handler.onBoard(player)
      local unit, list = player.unit, {}
      local men = troops(unit)
      if men then list[1] = { id = "troops", name = "Troops", type = "Troops", troops = true, count = 1, amount = #men.units .. " men", weight = men.weight } end
      local names, groups = group(crates(unit), function(crate) return crate.desc or "Crate" end)
      for _, name in ipairs(names) do
        list[#list + 1] = { id = "C" .. name, name = name, type = "Crates", count = #groups[name], amount = tostring(#groups[name]), weight = (groups[name][1].weight or 0) * #groups[name],
          button = "Unload all", note = "Unload drops every crate on board" }
      end
      return list
    end

    function handler.needs(wanted)
      for _, menu in pairs(ctld.spawnableCrates) do
        for _, crate in ipairs(menu) do if crate.desc and crate.desc:lower() == wanted and not crate.multiple then return crate.cratesRequired or 1 end end
      end
    end

    function handler.status(player)
      if not setUp(player.unit) then return "CTLD has not set up this aircraft" end
      return "Crates: " .. #crates(player.unit) .. " of " .. room(player.unit)
    end

    function handler.check(player, action, item)
      local unit = player.unit
      local air = ctld.inAir(unit)
      if not setUp(unit) then return false, "CTLD has not set up this aircraft." end
      if action == "load" then
        if air then return false, "Land first." end
        if item.troops then
          if ctld.troopsOnboard(unit, true) then return false, "Unload the troops on board first." end
          local zone = ctld.inPickupZone(unit)
          if not zone.inZone then return false, "Go to a pickup zone first." end
          if zone.limit < 1 then return false, "This zone has no more troops." end
        else
          if not ctld.inLogisticsZone(unit) then return false, "Go to a supply point first." end
          local wait = (ctld.crateWait or {})[unit:getPlayerName()]
          if wait and wait > timer.getTime() then return false, "Wait a moment before asking for another crate." end
        end
      elseif action == "pickUp" then
        if not ctld.loadCrateFromMenu then return false, "This server does not allow it. Hover over the crate instead." end
        if air then return false, "Land first." end
        if item.close == 0 then return false, "Move closer to the crate." end
        if #crates(unit) >= room(unit) then return false, "No room for more crates." end
      elseif action == "build" then
        if air then return false, "Land first." end
        if ctld.inLogisticsZone(unit) or not ctld.farEnoughFromLogisticZone(unit) then return false, "Too close to a supply point. Take it further away." end
        if item.short then return false, item.short end
      elseif item.troops then
        if (air or ctld.heightDiff(unit) > 40) and not ctld.safeToFastRope(unit) then
          local rope = ctld.enableFastRopeInsertion ~= false and tonumber(ctld.fastRopeMaximumHeight)
          if not rope then return false, "Land first. This server does not allow unloading in a hover." end
          return false, Cargo.notHovering(ctld.heightDiff(unit) > rope + 3, mist.vec.mag(unit:getVelocity()) >= 2.2, nil, rope)
        end
      elseif ctld.heightDiff(unit) > 40 then return false, "Too high. The crates would be destroyed." end
      return true
    end

    function handler.load(player, item)
      local unit = player.unit
      if item.troops then
        if ctld.loadTroopsFromZone({ unit:getName(), true, item.raw, false }) and ctld.troopsOnboard(unit, true) then return true, item.name .. " boarded." end
      else
        local before = onGround(unit)
        ctld.spawnCrate({ unit:getName(), item.raw.weight })
        local needs = not item.raw.multiple and item.raw.cratesRequired or 1
      if onGround(unit) > before then return true, item.name .. " is on the ground close by." .. (needs > 1 and " This is 1 of " .. needs .. " crates." or "") .. " Load it from Nearby." end
      end
      return false, SEE_MESSAGE
    end

    function handler.pickUp(player)
      local unit = player.unit
      local before = #crates(unit)
      ctld.loadNearbyCrate(unit:getName())
      local loaded = #crates(unit) - before
      if loaded > 0 then return true, "Loaded " .. loaded .. " crate(s)." end
      return false, SEE_MESSAGE
    end

    function handler.build(player, item)
      local before = onGround(player.unit)
      ctld.unpackCrates({ player.unit:getName() })
      if onGround(player.unit) < before then return true, "Built. " .. item.note:gsub("^builds ", "") .. "." end
      return false, "Not built. See the message at the top right."
    end

    function handler.unload(player, item)
      local unit = player.unit
      if item.troops then
        ctld.unloadTroops({ unit:getName(), true })
        if not ctld.troopsOnboard(unit, true) then return true, "The troops are out." end
      else
        ctld.dropSlingCrate({ unit:getName() })
        if #crates(unit) == 0 then return true, "All crates are out." end
      end
      return false, SEE_MESSAGE
    end

    add(handler)
  end
end
