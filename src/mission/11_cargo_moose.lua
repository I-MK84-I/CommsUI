-- MOOSE CTLD. It stays in charge: we check its rules first, press its buttons, and compare before and after.
do
  local report, once, add = Tools.report, Tools.once, Cargo.add
  local remember, kilos, missing, count, group, SEE_MESSAGE = Cargo.remember, Cargo.kilos, Cargo.missing, Cargo.count, Cargo.group, Cargo.SEE_MESSAGE

  -- "extra" is optional. Foothold uses all of it:
  --   dcsStatics = true          players load objects with DCS itself, in every aircraft
  --   show(cargo, type)          true for cargo that is hidden from CTLD's own menu but should be here
  --   cost(cargo)                a price and a rank
  --   may(player, price, rank)   true, or false and a reason
  --   status(player)             a text for the line above the list
  function CommsUI.cargo.moose(my, name, extra)
    extra = extra or {}
    if type(my) ~= "table" or not CTLD then return report("PROBLEM: CommsUI.cargo.moose needs your CTLD object, and MOOSE must be loaded first") end
    local version = tostring(my.version or CTLD.version)
    local lost = missing(my, { "GetLoadedCargo", "IsUnitInZone", "IsUnitInAir", "CanHoverLoad", "IsCorrectHover", "_GetUnitCapabilities", "_GetMaxLoadableMass",
      "_LoadTroops", "_GetCrates", "_FindCratesNearby", "_LoadSingleCrateSet", "_UnloadSingleCrateSet", "_UnloadSingleTroopByID", "_BuildCrates",
      "_RefreshDropCratesMenu", "_RefreshDropTroopsMenu" })
    if lost then return report("PROBLEM: MOOSE CTLD " .. version .. " is not supported. It has no " .. lost) end
    report("MOOSE CTLD version " .. version)

    local KIND, ZONES = CTLD_CARGO.Enum, CTLD.CargoZoneType
    local handler = { name = name or "MOOSE CTLD", side = my.coalition }

    local function isTroops(cargo) local kind = cargo:GetType() return kind == KIND.TROOPS or kind == KIND.ENGINEERS end
    local function byGroundCrew(cargo, unit)
      return KIND.GCLOADABLE ~= nil and cargo:GetType() == KIND.GCLOADABLE or my.enableChinookGCLoading and cargo:GetType() == KIND.STATIC and (extra.dcsStatics or my:IsHook(unit))
        or my.UseC130LoadAndUnload and my.IsC130J and my:IsC130J(unit) or false
    end
    local function byHand(unit)                                  -- how players load what CTLD leaves to DCS
      return "DCS's own cargo screen" .. (unit:IsHelicopter() and " or a sling load" or "")
    end
    local function who(player)
      local unit = UNIT:FindByName(player.unit:getName())
      return unit and unit:GetGroup(), unit
    end
    local function nameOf(cargo, ofGroup)                        -- the name players know, in their language if the script offers that
      local text = my._GetCargoDisplayNameForGroup and my:_GetCargoDisplayNameForGroup(cargo, ofGroup) or cargo.GetDisplayName and cargo:GetDisplayName()
      return type(text) == "string" and text ~= "" and text or cargo:GetName()
    end
    local function landOrHover(unit)                             -- what a pilot can do, with CTLD's own limits
      if my.IsFixedWing and my:IsFixedWing(unit) or not tonumber(my.minimumHoverHeight) or not tonumber(my.maximumHoverHeight) then return "Land first." end
      local at = unit:GetDCSObject():getPoint()
      return Cargo.notHovering(at.y - land.getHeight({ x = at.x, y = at.z }) > my.maximumHoverHeight, unit:GetVelocityMPS() > 2, my.minimumHoverHeight, my.maximumHoverHeight)
    end
    -- Some aircraft may drop cargo while flying past, others only from a hover
    local function mayDrop(unit)
      if my.IsFixedWing and my:IsFixedWing(unit) and not my:IsHook(unit) then
        return my.IsCorrectFlightParameters and my:IsCorrectFlightParameters(unit), "Land first, or fly at the right height and speed to drop it."
      end
      return my:IsCorrectHover(unit), landOrHover(unit)
    end
    local function inZone(player, unit, kind) return (remember("zone" .. tostring(kind) .. handler.number, player.unit, function() return (my:IsUnitInZone(unit, kind)) end)) end
    local function atSupply(player, unit) return inZone(player, unit, ZONES.LOAD) or inZone(player, unit, ZONES.SHIP) end
    local function doorShut(unit) return my.pilotmustopendoors and not UTILS.IsLoadingDoorOpen(unit:GetName()) end
    local function reach() return my.CrateDistance or 35 end
    -- Gives the crates on the ground close by, and those that players loaded with DCS itself. CTLD sees both as close by
    local function near(player)
      local ofGroup, unit = who(player)
      if not unit then return {}, {} end
      return remember("near" .. handler.number, player.unit, function()
        local all, list, inside, aboard = {}, {}, {}, {}
        if player.unit.getCargosOnBoard then
          local ok, objects = pcall(player.unit.getCargosOnBoard, player.unit)
          for _, one in pairs(ok and type(objects) == "table" and objects or {}) do
            local known, name = pcall(StaticObject.getName, one)
            if known and name then aboard[name] = true end
          end
        end
        for _, cargo in pairs((my:_FindCratesNearby(ofGroup, unit, reach(), true, true))) do all[#all + 1] = cargo end   -- numbered differently in each version
        table.sort(all, function(a, b) return a:GetID() < b:GetID() end)
        for _, cargo in ipairs(all) do
          local static = cargo:GetPositionable()
          local into = static and aboard[static:GetName()] and inside or list
          into[#into + 1] = cargo
        end
        return list, inside
      end)
    end
    local function space(player, unit) return (remember("space" .. handler.number, player.unit, function() return my:_GetMaxLoadableMass(unit) end)) end
    local function buildable(cargo)
      return (cargo:WasDropped() or not my.movecratesbeforebuild) and not cargo:IsRepair() and not cargo:IsStatic()
    end

    -- Troops on the ground that can be picked up again
    local function waitingTroops(unit)
      local groups, distance = {}, reach() * (my.ExtractFactor or 1)
      if not my._ExtractTroops or not my._GetDistance or not next(my.DroppedTroops or {}) then return groups, distance end
      local at, now, known = unit:GetCoord(), timer.getTime(), {}
      for _, cargo in pairs(my.Cargo_Troops or {}) do
        local first = cargo:GetTemplates()
        known[type(first) == "table" and first[1] or first or ""] = cargo
      end
      for _, one in pairs(my.DroppedTroops) do
        local cargo = one:IsAlive() and known[one:GetName():match("(.+)-(.+)$") or ""]
        if cargo and now - (one.ExtractTime or now - 310) > 300 then
          local far = my:_GetDistance(one:GetCoord(), at)
          if far ~= -1 and far <= distance then groups[#groups + 1] = cargo end
        end
      end
      return groups, distance
    end

    function handler.available(player)
      local ofGroup, unit = who(player)
      if not unit then return {} end
      local can, list = my:_GetUnitCapabilities(unit), {}
      local function add(from, type)
        for _, cargo in pairs(from or {}) do
          local shown = not cargo.DontShowInMenu or extra.show ~= nil and extra.show(cargo, type)
          if shown and type == "Troops" and (cargo:GetCratesNeeded() or 1) > (can.trooplimit or 0) then shown = false end
          if shown and cargo:UnitCanCarry(unit) then
            local stock, needs = cargo:GetStock(), cargo:GetCratesNeeded() or 1
            local troops = type == "Troops"
            local price, rank = 0, 0
            if extra.cost then price, rank = extra.cost(cargo) end
            local notes = {}
            if price > 0 then notes[1] = "costs " .. price .. " credits" .. (rank > 0 and ", needs rank " .. rank or "") end
            if tonumber(stock) and tonumber(stock) >= 0 then notes[#notes + 1] = tostring(stock) .. " left in stock" end
            list[#list + 1] = { id = type:sub(1, 1) .. tostring(cargo:GetID()), name = nameOf(cargo, ofGroup) .. (price > 0 and " [" .. price .. "]" or ""), price = price, rank = rank,
              plain = nameOf(cargo, ofGroup), type = not troops and my.usesubcats and cargo.Subcategory or type, kind = type, raw = cargo, troops = troops,
              weight = (cargo.PerCrateMass or 0) * (troops and needs or 1), each = not troops and needs > 1,
              amount = type == "Crates" and needs .. (needs == 1 and " crate" or " crates") or troops and needs .. (needs == 1 and " man" or " men") or "1",
              button = not troops and "Request" or nil,
              note = notes[1] and table.concat(notes, ", ") or nil }
          end
        end
      end
      if can.troops then add(my.Cargo_Troops, "Troops") end
      if can.crates then add(my.Cargo_Crates, "Crates"); add(my.Cargo_Statics, "Object") end
      table.sort(list, function(a, b) if a.kind ~= b.kind then return a.kind > b.kind end if a.type ~= b.type then return a.type < b.type end return a.name < b.name end)
      return list
    end

    function handler.nearby(player)
      local ofGroup, unit = who(player)
      if not unit then return {} end
      local found, list, some, ready, waiting = near(player), {}, false, {}, {}
      local names, groups = group(found, function(cargo) return cargo:GetName() end)
      for _, name in ipairs(names) do
        local same, first = groups[name], groups[name][1]
        local needs, moved = first:GetCratesNeeded() or 1, 0
        for _, cargo in ipairs(same) do if buildable(cargo) then moved = moved + 1 end end
        list[#list + 1] = { id = name, name = nameOf(first, ofGroup), type = "On the ground", raw = first, weight = first.PerCrateMass, each = true,
          amount = #same .. " of " .. needs, note = byGroundCrew(first, unit) and "load this with " .. byHand(unit) or nil }
        if not first:IsRepair() and not first:IsStatic() then
          some = true
          if moved >= needs then ready[#ready + 1] = nameOf(first, ofGroup) else waiting[#waiting + 1] = name end
        end
      end
      if some then
        list[#list + 1] = { id = "build", action = "build", name = "Build", type = "Everything ready", ready = #ready > 0, enough = #waiting > 0,
          note = #ready > 0 and "ready: " .. table.concat(ready, ", ") or "nothing is ready yet" }
      end
      if my:_GetUnitCapabilities(unit).troops then
        local groups, distance = waitingTroops(unit)
        if #groups > 0 then
          local least = math.huge
          for _, cargo in ipairs(groups) do least = math.min(least, cargo:GetCratesNeeded() or 1) end
          list[#list + 1] = { id = "extract", extract = true, least = least, name = "Troops on the ground", type = "Troops", button = "Pick up",
            amount = #groups .. (#groups == 1 and " group" or " groups"), note = string.format("takes every group within %.0f m that fits", distance) }
        end
      end
      return list
    end

    function handler.onBoard(player)
      local list = {}
      local ofGroup, unit = who(player)
      if not unit then return nil end                            -- not known is not the same as empty
      local _, _, cargo = my:GetLoadedCargo(unit)
      local still = {}
      for _, one in pairs(cargo) do if not one:WasDropped() then still[#still + 1] = one end end
      local names, groups = group(still, function(one) return one:GetName() end)
      for _, name in ipairs(names) do
        local first, troops = groups[name][1], isTroops(groups[name][1])
        local each = (first.PerCrateMass or 0) * (troops and first:GetCratesNeeded() or 1)
        list[#list + 1] = { id = name, name = nameOf(first, ofGroup), type = troops and "Troops" or "Crates", raw = first, troops = troops, key = name, count = #groups[name],
          amount = tostring(#groups[name]), weight = each * #groups[name], note = byGroundCrew(first, unit) and "unload this with " .. byHand(unit) or nil }
      end
      local _, inside = near(player)
      names, groups = group(inside, function(one) return one:GetName() end)
      for _, name in ipairs(names) do
        local first = groups[name][1]
        list[#list + 1] = { id = "dcs:" .. name, byDcs = true, name = nameOf(first, ofGroup), type = "Loaded with DCS", raw = first, key = name, count = #groups[name], amount = tostring(#groups[name]),
          weight = (first.PerCrateMass or 0) * #groups[name], note = "unload this with DCS's own cargo screen" }
      end
      return list
    end

    -- How many crates make one set, for supply tasks. Nil when CTLD does not know this cargo
    function handler.needs(wanted)
      for kind, from in pairs({ troops = my.Cargo_Troops or {}, crates = my.Cargo_Crates or {}, objects = my.Cargo_Statics or {} }) do
        for _, cargo in pairs(from) do
          if cargo:GetName():lower() == wanted or tostring(cargo.GetDisplayName and cargo:GetDisplayName()):lower() == wanted then return kind == "crates" and cargo:GetCratesNeeded() or 1 end
        end
      end
    end

    function handler.status(player)
      local _, unit = who(player)
      if not unit then return nil end
      local can = my:_GetUnitCapabilities(unit)
      if not can.troops and not can.crates then return "This aircraft cannot carry cargo" end
      local troops, crates = my:GetLoadedCargo(unit)
      local more = extra.status and extra.status(player)
      return string.format("Troops: %d of %d     Crates: %d of %d     Space left: %s", troops, can.trooplimit or 0, crates, can.cratelimit or 0,
        kilos(math.max(0, space(player, unit)))) .. (more and "     " .. more or "")
    end

    function handler.check(player, action, item)
      local _, unit = who(player)
      if not unit then return false, "Your aircraft was not found." end
      if not (my.CtldUnits or {})[unit:GetName()] then return false, "CTLD has not set up this aircraft yet." end
      if item.byDcs then return false, "Use DCS's own cargo screen for this one." end
      if item.extract then
        if my:IsUnitInAir(unit) and not my:IsCorrectHover(unit) then return false, landOrHover(unit) end
        if doorShut(unit) then return false, "Open the loading door first." end
        if (my:GetLoadedCargo(unit)) + item.least > (my:_GetUnitCapabilities(unit).trooplimit or 0) then return false, "Not enough seats left." end
        return true
      end
      if (action == "pickUp" or action == "unload" and not item.troops) and byGroundCrew(item.raw, unit) then return false, "Use " .. byHand(unit) .. " for this one." end
      local can, air = my:_GetUnitCapabilities(unit), my:IsUnitInAir(unit)
      local troops, crates = my:GetLoadedCargo(unit)
      if action == "load" then
        local stock = tonumber(item.raw:GetStock())
        if stock == 0 then return false, "Out of stock." end
        if not atSupply(player, unit) then return false, "Go to a supply zone first." end
        if item.troops then
          if air and not my:CanHoverLoad(unit) then return false, landOrHover(unit) end
          if doorShut(unit) then return false, "Open the loading door first." end
          if troops + (item.raw:GetCratesNeeded() or 1) > (can.trooplimit or 0) then return false, "Not enough seats left." end
          if item.weight > space(player, unit) then return false, "Too heavy." end
        elseif #near(player) >= (can.cratelimit or 0) then return false, "There are enough crates here. Load or build those first." end
        if extra.may then
          local ok, why = extra.may(player, item.price, item.rank)
          if not ok then return false, why end
        end
      elseif action == "pickUp" then
        if air and not my:CanHoverLoad(unit) then return false, landOrHover(unit) end
        if doorShut(unit) then return false, "Open the loading door first." end
        if crates >= (can.cratelimit or 0) then return false, "No room for more crates." end
        if (item.raw:GetMass() or 0) > space(player, unit) then return false, "Too heavy." end
      elseif action == "build" then
        if air then return false, "Land first." end
        local blocked = my.nobuildinloadzones and inZone(player, unit, ZONES.LOAD)
        if blocked and my._IsBuildBlockedInLoadZone then blocked = my:_IsBuildBlockedInLoadZone(unit) end
        if blocked then return false, "Not inside a supply zone. Take the crates further away." end
        if not item.ready then return false, my.movecratesbeforebuild and "Not enough crates here that have been carried by an aircraft." or "Not enough crates here." end
      elseif action == "unload" then
        if air then
          local ok, why = mayDrop(unit)
          if not ok then return false, why end
        end
        if doorShut(unit) then return false, "Open the loading door first." end
        if not item.troops and not my.dropcratesanywhere and not inZone(player, unit, ZONES.DROP) then return false, "Go to a drop zone first." end
      end
      return true
    end

    function handler.load(player, item)
      local ofGroup, unit = who(player)
      if item.troops then
        local before = my:GetLoadedCargo(unit)
        my:_LoadTroops(ofGroup, unit, item.raw)
        if (my:GetLoadedCargo(unit)) > before then return true, item.plain .. " boarded." end
      else
        local before = count(my.Spawned_Cargo)
        my:_GetCrates(ofGroup, unit, item.raw)
        if count(my.Spawned_Cargo) > before then return true, item.plain .. " is on the ground close by. " .. (byGroundCrew(item.raw, unit) and "Load it with " .. byHand(unit) .. "." or "Open Nearby to load it.") end
      end
      return false, SEE_MESSAGE
    end

    function handler.pickUp(player, item)
      local ofGroup, unit = who(player)
      local menBefore, before = my:GetLoadedCargo(unit)
      if item.extract then
        my:_ExtractTroops(ofGroup, unit)
        local more = (my:GetLoadedCargo(unit)) - menBefore
        if more > 0 then return true, more .. (more == 1 and " man is" or " men are") .. " coming on board." end
        return false, SEE_MESSAGE
      end
      my:_LoadSingleCrateSet(ofGroup, unit, item.raw:GetName())
      local _, after = my:GetLoadedCargo(unit)
      if after > before then return true, "Loaded " .. after - before .. " crate(s) of " .. item.name .. "." end
      return false, SEE_MESSAGE
    end

    function handler.build(player)
      local ofGroup, unit = who(player)
      local before = count(my.Spawned_Cargo)
      my:_BuildCrates(ofGroup, unit)
      if count(my.Spawned_Cargo) < before then return true, "Building has started." end
      return false, SEE_MESSAGE
    end

    function handler.unload(player, item)
      local ofGroup, unit = who(player)
      local troopsBefore, cratesBefore = my:GetLoadedCargo(unit)
      if item.troops then
        my:_RefreshDropTroopsMenu(ofGroup, unit)                -- makes CTLD bring its own list up to date
        local _, _, cargo = my:GetLoadedCargo(unit)
        local chosen
        for _, one in pairs(cargo) do
          if one:GetName() == item.id and not one:WasDropped() and (not chosen or one:GetID() < chosen) then chosen = one:GetID() end
        end
        if chosen then my:_UnloadSingleTroopByID(ofGroup, unit, chosen, 1) end
      else
        my:_RefreshDropCratesMenu(ofGroup, unit)
        for index, set in ipairs((my.CrateGroupList or {})[unit:GetName()] or {}) do
          if set[1] and set[1]:GetName() == item.id and not set[1]:WasDropped() then my:_UnloadSingleCrateSet(ofGroup, unit, index); break end
        end
      end
      local troops, crates = my:GetLoadedCargo(unit)
      if troops < troopsBefore or crates < cratesBefore then return true, "Unloaded " .. item.name .. "." end
      return false, SEE_MESSAGE
    end

    add(handler)
  end
end
