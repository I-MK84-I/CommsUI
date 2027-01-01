-- Foothold. This only reads Foothold's running missions. Foothold has no joining, so a player only signs up in this
-- window, which has no effect on Foothold, its rewards or its menus.
do
  local report, once, connect, finish, clock = Tools.report, Tools.once, Tasks.connect, Tasks.finish, Tools.clock
  local wrap, degreesOf, milesTo = Tools.wrap, Tools.coordinates, Tools.distance
  local threatNear, levelFor, WORDS, AGAIN = Threat.near, Threat.ofUnit, Threat.WORDS, Threat.AGAIN

  function CommsUI.tasks.foothold(options)
    options = options or {}
    local lost = {}
    if type(mc) ~= "table" or type(mc.missions) ~= "table" then lost[#lost + 1] = "mc.missions"
    else
      for _, name in ipairs({ "decodeMessage", "isMissionVisibleToSide", "getMissionSide", "getMissionFlagName" }) do
        if type(mc[name]) ~= "function" then lost[#lost + 1] = "mc:" .. name end
      end
    end
    if type(bc) ~= "table" or type(bc.zones) ~= "table" then lost[#lost + 1] = "bc.zones" end
    local languages = FH_L10N or FootholdLocalization
    if type(languages) ~= "table" or type(languages.ForGroup) ~= "function" or type(languages.ForLocale) ~= "function" then lost[#lost + 1] = "FH_L10N:ForGroup" end
    if #lost > 0 then return report("PROBLEM: this Foothold version is not supported, or its scripts are not loaded yet. Missing: " .. table.concat(lost, ", ")) end

    local system, english = { name = "Foothold", tabs = { "Missions", "Strike" } }, languages:ForLocale("EN")
    local runs, runOf, lastRun = {}, {}, 0            -- every running mission gets a number, a new one each time it starts
    local signedUp = {}                               -- by player number: the run they signed up for

    local zoneNames = {}
    for _, zone in ipairs(bc.zones) do
      local name = zone.zone
      if type(name) == "string" and not name:lower():find("hidden", 1, true) then zoneNames[#zoneNames + 1] = name end
    end
    table.sort(zoneNames, function(a, b) return #a > #b end)            -- "Incirlik Defence" before "Incirlik"

    local function text(mission, what, translator)
      local ok, result = pcall(mc.decodeMessage, mc, mission[what], translator)
      return ok and type(result) == "string" and result ~= "" and result or nil
    end

    -- The first zone that a text names, as a whole word
    local function zoneIn(where)
      local best, bestAt
      for _, name in ipairs(zoneNames) do
        local from = 1
        while where do
          local a, b = where:find(name, from, true)
          if not a then break end
          if not where:sub(a - 1, a - 1):find("%w") and not where:sub(b + 1, b + 1):find("%w") then
            if not bestAt or a < bestAt then best, bestAt = name, a end
            break
          end
          from = b + 1
        end
      end
      return best
    end

    -- What Foothold knows about the targets. A position is used only when Foothold itself put a mark on the map.
    local function targets(run)
      local event = run.mission.idleAttackEvent          -- some missions are linked to their targets only through this
      local flag = mc:getMissionFlagName(run.mission) or type(event) == "table" and event.id
      if not flag then return nil end
      local left, reward, point, any = 0, 0, nil, false
      local function add(tab, key)
        any, left, reward = true, left + (tab.remaining or 0), reward + (tab.reward or 0)
        run.tabs[tab] = true
        if point or not (MissionMarks and MissionMarks[key]) then return end
        for name in pairs(tab.alive or {}) do
          local object = Unit.getByName(name) or StaticObject.getByName(name)
          if object and object:isExist() then point = object:getPoint() break end
        end
        for _, object in ipairs(not point and tab.objects or {}) do          -- buildings on the map, held by MOOSE
          local ok, at = pcall(function() return object:GetVec3() end)
          if ok and type(at) == "table" and at.x and at.z then point = at break end
        end
      end
      for key, tab in pairs(MissionGroups or {}) do if tab.flag == flag or key == flag then add(tab, key) end end
      if ScoreTargets and ScoreTargets[flag] then add(ScoreTargets[flag], flag) end
      if not any then return nil end
      return { left = left, reward = reward, point = point }
    end

    -- Air missions: the enemy aircraft themselves, when Foothold names them. Nil when they are not aircraft
    local function threatOfAircraft(run)
      local now = timer.getTime()
      if now < (run.airNext or 0) then return run.air end
      run.airNext, run.air = now + AGAIN, nil
      local worst
      for tab in pairs(run.tabs) do
        for name in pairs(tab.alive or {}) do
          local unit = Unit.getByName(name)
          if unit and unit:isExist() then
            local category = unit:getDesc().category
            if category ~= Unit.Category.AIRPLANE and category ~= Unit.Category.HELICOPTER then return nil end
            worst = math.max(worst or 0, levelFor(unit))
          end
        end
      end
      run.air = worst and WORDS[worst]
      return run.air
    end
    local AIR = { CAP = true, INTERCEPT = true }
    local function threatFor(run, place)
      if run.threat then return run.threat end           -- rated before: nothing to do
      local fine, word = pcall(function()
        local new = threatOfAircraft(run) or not AIR[tostring(run.mission.missionType):upper()] and place and threatNear(place, run.side)
        run.threat = new or nil
        return run.threat
      end)
      if not fine then once("PROBLEM: no threat could be worked out: " .. tostring(word)) end
      return fine and word or "-"
    end

    local function pilots(run)
      local names = {}
      for _, name in pairs(run.pilots) do names[#names + 1] = name end
      table.sort(names)
      return names
    end

    local function signedLine(names)
      return "Signed up: " .. (#names > 0 and table.concat(names, ", ") or "nobody yet") .. (options.limit and "     Room for " .. math.max(0, options.limit - #names) .. " more" or "")
    end

    -----------------------------------------------------------------------
    -- Transport missions: crates for the C-130J between two bases. Foothold keeps them apart from its other missions.
    -----------------------------------------------------------------------
    local CARGO = { smallISO = "SPECIAL_DELIVERY_CARGO_SMALL_ISO", cds = "SPECIAL_DELIVERY_CARGO_CDS", largeISO = "SPECIAL_DELIVERY_CARGO_LARGE_ISO", ammo = "SPECIAL_DELIVERY_CARGO_AMMO" }
    local function say(translator, how, ...)
      local ok, result = pcall(translator[how], translator, ...)
      return ok and type(result) == "string" and result or nil
    end
    -- What a transport mission says when it starts gives its title and the two bases, in any situation.
    -- The crates and the reward are only there once somebody on the server has taken a C-130J.
    local function deliveryOf(mission)
      if not mission.isRunning or type(mission.messageStart) ~= "function" then return nil end
      local live, active = pcall(mission.isActive)
      if not live or not active then return nil end
      local found = {}
      local listener = { Get = function(_, key) return tostring(key) end }
      function listener.Format(_, key, first, second)
        key = tostring(key)
        if key:find("^SPECIAL_DELIVERY_TITLE_") then found.titleKey, found.to = key, first
        elseif key == "SPECIAL_DELIVERY_ROUTE" then found.from, found.to = first, second end
        return key
      end
      if not pcall(mission.messageStart, listener) or type(found.from) ~= "string" or type(found.to) ~= "string" then
        once("PROBLEM: a transport mission of this Foothold could not be read")
        return nil
      end
      found.key = found.from .. ">" .. found.to .. ">" .. tostring(found.titleKey)
      return found
    end
    local function offerFor(run)
      local special = Foothold_ctld.specialDelivery
      for _, menus in pairs(type(special) == "table" and type(special.groups) == "table" and special.groups or {}) do
        for offer in pairs(menus.routes or {}) do
          if offer.active and offer.source.zone == run.from and offer.target.zone == run.to and offer.story.titleKey == run.titleKey then return offer end
        end
      end
    end
    -- Foothold loads its CTLD later, but the bases these missions leave from are already marked
    for _, zone in ipairs(bc.zones or {}) do
      if zone.c130DeliveryOrigin then system.tabs[#system.tabs + 1] = "Transport" break end
    end

    local function describeTransport(run, player, translator)
      local names, details, targets, distance, under = pilots(run), {}, "", "", false
      if not run.offer then
        local ok, offer = pcall(offerFor, run)
        run.offer = ok and offer or nil
      end
      local offer = run.offer
      local heading = run.titleKey and say(translator, "Format", run.titleKey, run.to)
      if heading then details[1] = heading end
      local brief = run.titleKey and say(translator, "Get", (run.titleKey:gsub("_TITLE_", "_STORY_")))
      if brief then wrap(brief, details, #details + 2) end
      if offer then
        local story, delivered = offer.story, 0
        details[#details + 1] = string.format("Cargo: %d x %s, only for the C-130J%s", story.count, CARGO[story.cargo] and say(translator, "Get", CARGO[story.cargo]) or tostring(story.cargo), bc.playerRewardsOn and "     Reward: " .. tostring(offer.reward) or "")
        under = offer.run ~= nil
        for _, piece in ipairs(under and offer.run.order and offer.run.order.pieces or {}) do if piece.delivered then delivered = delivered + 1 end end
        targets = delivered .. "/" .. story.count
      else details[#details + 1] = "Only for the C-130J. The cargo shows once a pilot has taken one." end
      local from, to = trigger.misc.getZone(run.from), trigger.misc.getZone(run.to)
      if from and from.point then
        distance = milesTo(from.point, player)
        details[#details + 1] = "From " .. run.from .. ": " .. degreesOf(from.point)
      end
      if to and to.point then details[#details + 1] = "To " .. run.to .. ": " .. degreesOf(to.point) end
      details[#details + 1] = signedLine(names)
      return {
        id = tostring(run.number), tab = "Transport", name = run.title, raw = run, count = #names, details = details,
        status = under and "Under way" or #names > 0 and "Active" or "Open", threat = threatFor(run, to and to.point), targets = targets,
        pilots = options.limit and #names .. "/" .. options.limit or tostring(#names), distance = distance, mine = signedUp[player.id] == run,
      }
    end

    -----------------------------------------------------------------------
    -- Joint missions: Foothold's own parties of 2 to 4 pilots, who share the credits of missions. Everything here
    -- is done by Foothold itself, by the same functions as its F10 menu.
    -----------------------------------------------------------------------
    local joint = true
    for _, name in ipairs({ "_jointRequestPlayer", "_jointAcceptRequest", "_jointDenyRequest", "_jointLeave", "_jointGetActiveIncomingRequests", "_jointPartyForPlayer", "_jointPartyMembers", "_jointPartySize", "_jointPartyHost" }) do
      if type(bc[name]) ~= "function" then joint = false; report("No Joint tab: this Foothold has no bc:" .. name) break end
    end
    if joint then
      system.tabs[#system.tabs + 1] = "Joint"
      local MOST = BattleCommander and BattleCommander.JOINT_MAX_MEMBERS or 4
      local ABOUT = { "Pilots in a party share the credits earned from missions. Other kills are not shared.", "A party has 2 to " .. MOST .. " pilots. A request stays open for two minutes." }

      -- The player as Foothold knows them, or nil. Foothold only knows who sits in the first seat.
      local function me(player)
        if not player.unit then return nil end
        local group = player.unit:getGroup():getID()
        local name, owner = (bc.playerNames or {})[group], (bc.jointMenuOwnersByGroup or {})[group]
        if name and owner and owner.player == name and name == player.unit:getPlayerName() then return name, group, owner.side end
      end
      local function asked(side, target, by)
        local one = (((bc.jointRequests or {})[side] or {})[target] or {})[by]
        return one ~= nil and timer.getTime() < (one.expiresAt or 0)
      end
      local function about(first)
        local lines = {}
        for i, line in ipairs(first or {}) do lines[i] = line end
        for _, line in ipairs(ABOUT) do lines[#lines + 1] = line end
        return lines
      end

      function system.note(player)
        local name = me(player)
        local party = name and bc:_jointPartyForPlayer(name)
        return party and "Party: " .. table.concat((bc:_jointPartyMembers(party, false)), ", ") or nil
      end

      function system.lines(player)
        local name, group, side = me(player)
        local lines = {}
        if not name then return lines end
        local party = bc:_jointPartyForPlayer(name)
        local size = party and bc:_jointPartySize(party) or 0
        for _, entry in ipairs(bc:_jointGetActiveIncomingRequests(side, name)) do
          local other, theirs = entry.player, bc:_jointPartyForPlayer(entry.player)
          local text = theirs and (party and "Request from " .. other or other .. " invites you to their party") or party and other .. " wants to join your party" or other .. " wants to form a party with you"
          local id = tostring(entry.request.requesterGroupId or other)
          local left = "This request is open for another " .. math.max(5, math.ceil(((entry.request.expiresAt or 0) - timer.getTime()) / 10) * 10) .. " seconds or so."
          lines[#lines + 1] = { tab = "Joint", id = "yes:" .. id, name = text, status = "Request", button = "Accept", details = about({ left }), what = "accept", other = other, count = true }
          lines[#lines + 1] = { tab = "Joint", id = "no:" .. id, name = "      Decline the request of " .. other, button = "Decline", details = about({ left }), what = "deny", other = other }
        end
        if party then
          lines[#lines + 1] = { tab = "Joint", id = "party", name = "Your party: " .. table.concat((bc:_jointPartyMembers(party, false)), ", "), status = "Party", pilots = size .. "/" .. MOST,
            button = "Leave", details = about(), what = "leave" }
        end
        -- Who can be asked, by the same rules as Foothold's own menu
        if size < MOST then
          local parties, open = {}, {}
          for otherGroup in pairs((bc.jointMenuOwnersBySide or {})[side] or {}) do
            local owner = bc.jointMenuOwnersByGroup[otherGroup]
            if owner and otherGroup ~= group and owner.player ~= name and not (bc.jointRejoinPairs and bc.jointRejoinPairs[owner.player]) and (type(MissionsRootMenus) ~= "table" or MissionsRootMenus[otherGroup]) then
              local theirs = bc:_jointPartyForPlayer(owner.player)
              if not theirs then open[#open + 1] = { player = owner.player, group = otherGroup, text = party and "Invite " .. owner.player .. " to your party" or "Form a party with " .. owner.player }
              elseif not party and bc:_jointPartySize(theirs) < MOST then
                local host = bc:_jointPartyHost(theirs)
                if not parties[theirs] or owner.player == host then parties[theirs] = { player = owner.player, group = otherGroup, text = "Join the party of " .. tostring(host), pilots = bc:_jointPartySize(theirs) .. "/" .. MOST } end
              end
            end
          end
          for _, one in pairs(parties) do open[#open + 1] = one end
          table.sort(open, function(a, b) return a.text < b.text end)
          for _, one in ipairs(open) do
            local waiting = asked(side, one.player, name)
            lines[#lines + 1] = { tab = "Joint", id = "ask:" .. one.group, name = one.text, status = waiting and "Asked" or "Open", pilots = one.pilots, button = "Ask", details = about(),
              what = "ask", other = one.player, off = waiting and "You asked this pilot. Wait for the answer." or nil }
          end
          if #open == 0 and not party then
            lines[#lines + 1] = { tab = "Joint", id = "nobody", name = "No other pilots to ask right now", button = "Ask", details = about(), off = "Other pilots of your side appear here once they are in an aircraft." }
          end
        end
        return lines
      end

      function system.use(player, line)
        local name, group, side = me(player)
        if not name then return false, "Foothold does not know you yet. Try again in a moment." end
        if line.what == "ask" then
          bc:_jointRequestPlayer(group, line.other, side)
          if not asked(side, line.other, name) then return false, "Foothold did not accept this. See its message." end
          return true, "You asked " .. line.other .. ". The request stays open for two minutes."
        elseif line.what == "accept" then
          bc:_jointAcceptRequest(group, line.other)
          local party = bc:_jointPartyForPlayer(name)
          if not party or party ~= bc:_jointPartyForPlayer(line.other) then return false, "Foothold did not accept this. See its message." end
          return true, "You are now in a party with " .. line.other .. "."
        elseif line.what == "deny" then
          bc:_jointDenyRequest(group, line.other)
          return true, "You declined the request of " .. line.other .. "."
        end
        bc:_jointLeave(group)
        if bc:_jointPartyForPlayer(name) then return false, "Foothold did not accept this. See its message." end
        return true, "You left the party."
      end
    end

    local function describe(run, player, translator)
      if run.transport then return describeTransport(run, player, translator) end
      local title = (text(run.mission, "title", translator) or run.title):gsub("%s+", " ")
      local story, names, details, distance = text(run.mission, "description", translator), pilots(run), {}, ""
      local known = targets(run)
      local zone = run.zone
      local place, exact = known and known.point, true
      if not place and zone then
        local area = trigger.misc.getZone(zone)
        place, exact = area and area.point, false
      end
      if run.tag then title = title .. " [" .. run.tag .. "]" end
      if #title > 38 then details[1] = title end          -- too long for the list, so show it here in full
      if story then wrap(story, details, #details + 3) end
      if place then
        distance = milesTo(place, player)
        details[#details + 1] = (exact and "Target: " or "Zone " .. zone .. ": ") .. degreesOf(place)
      elseif zone then details[#details + 1] = "Zone: " .. zone end
      if known then details[#details + 1] = "Targets left: " .. known.left .. (known.reward > 0 and not (story and story:find(tostring(known.reward), 1, true)) and "     Reward: " .. known.reward or "") end
      details[#details + 1] = signedLine(names)
      return {
        id = tostring(run.number), tab = run.strike and "Strike" or "Missions", name = title, raw = run, count = #names, details = details, status = #names > 0 and "Active" or "Open",
        threat = threatFor(run, place), targets = known and tostring(known.left) or "-", pilots = options.limit and #names .. "/" .. options.limit or tostring(#names),
        distance = distance, mine = signedUp[player.id] == run,
      }
    end

    function system.tasks(player)
      local list = {}
      if not player.unit then return list end
      local translator = languages:ForGroup(player.unit:getGroup():getID())
      for _, run in pairs(runs) do
        if run.mission.isRunning and mc:isMissionVisibleToSide(run.mission, player.side) then list[#list + 1] = describe(run, player, translator) end
      end
      table.sort(list, function(a, b) return a.raw.number < b.raw.number end)
      return list
    end

    function system.check(player, does, task)
      local run, now = task.raw, signedUp[player.id]
      if runs[run.number] ~= run or not run.mission.isRunning then return false, "This mission has ended." end
      if does == "join" then
        if now then return false, "Leave your current mission first." end
        if options.limit and task.count >= options.limit then return false, "This mission is full." end
      elseif now ~= run then return false, "You are not signed up for this mission." end
      return true
    end

    function system.join(player, task)
      signedUp[player.id], task.raw.pilots[player.id] = task.raw, player.name
      return true, "You signed up for " .. task.name .. "."
    end

    local function signOff(player)
      local run = signedUp[player.id]
      if run then run.pilots[player.id], signedUp[player.id] = nil, nil end
    end
    function system.leave(player, task) signOff(player) return true, "You left " .. task.name .. "." end
    CommsUI.onPlayerLeft(signOff)

    local function stop(run, listed)
      runs[run.number], runOf[run.mission] = nil, nil
      -- Foothold says who won only for registered targets (all destroyed) and escorts (a failed one is taken off its list)
      local result, all = "Ended", next(run.tabs) ~= nil
      for tab in pairs(run.tabs) do if (tab.remaining or 1) > 0 then all = false end end
      if all then result = "Success" elseif run.mission.isEscortMission and not listed[run.mission] then result = "Failed" end
      if run.transport then result = run.offer and run.offer.completion and "Success" or "Ended" end
      local names = pilots(run)
      for id in pairs(run.pilots) do signedUp[id] = nil end
      local lines = {}
      if run.story then wrap(run.story, lines, 3) end
      lines[#lines + 1] = "Ended at " .. clock() .. " mission time"
      lines[#lines + 1] = "Signed up: " .. (#names > 0 and table.concat(names, ", ") or "nobody")
      system.side = run.side
      finish(system, tostring(run.number), run.title .. (run.tag and " [" .. run.tag .. "]" or ""), result, tostring(#names), lines)
      system.side = nil
    end

    local function watch(_, time)
      local ok, problem = pcall(function()
        local listed = {}
        for _, mission in ipairs(mc.missions) do
          listed[mission] = true
          local run = runOf[mission]
          if mission.isRunning and mission.missionType ~= "TRANSPORT" then
            local title = text(mission, "title", english)
            title = title and title:gsub("%s+", " ") or nil
            if run and title and title ~= run.title then stop(run, listed); run = nil end        -- the same mission, but now for another place
            if not run then
              lastRun = lastRun + 1
              run = { number = lastRun, mission = mission, title = title or "Mission", side = mc:getMissionSide(mission), pilots = {}, tabs = {} }
              -- The English texts name the zones in the same way as Foothold does
              run.zone = zoneIn(run.title) or zoneIn(text(mission, "description", english) or "")
              runs[lastRun], runOf[mission] = run, run
            end
            run.looks = (run.looks or 0) + 1
            if not run.strike and run.looks <= 10 and type(mc.isStrikeMission) == "function" then
              local ok, strike = pcall(mc.isStrikeMission, mc, mission)
              run.strike = ok and strike == true
            end
            run.story = text(mission, "description", english) or run.story
            targets(run)
          end
        end
        -- Missions with the same title are told apart by the name of their target, as in Foothold's own menu
        for _, run in pairs(runs) do
          for _, other in pairs(runs) do
            if other ~= run and other.title == run.title and other.side == run.side then
              local name = mc:getMissionFlagName(run.mission)
              run.tag = type(name) == "string" and name:gsub("%s+Fixed", "") or run.tag
            end
          end
        end
        for _, mission in ipairs(mc.missions) do
          if mission.missionType == "TRANSPORT" then
            local found, run = deliveryOf(mission), runOf[mission]
            if run and (not found or found.key ~= run.key) then stop(run, listed) end      -- Foothold uses the same place for its next one
            if found and not runOf[mission] then
              lastRun = lastRun + 1
              runs[lastRun] = { number = lastRun, mission = mission, title = found.from .. " to " .. found.to, side = mc:getMissionSide(mission), pilots = {}, tabs = {},
                transport = true, key = found.key, from = found.from, to = found.to, titleKey = found.titleKey }
              runOf[mission] = runs[lastRun]
            end
          end
        end
        for _, run in pairs(runs) do
          if run.transport then
            if not run.offer then pcall(function() run.offer = offerFor(run) end) end
          elseif not listed[run.mission] or not run.mission.isRunning then stop(run, listed) end
        end
      end)
      if not ok then once("PROBLEM while watching Foothold: " .. tostring(problem)) end
      return time + 2
    end
    timer.scheduleFunction(watch, nil, timer.getTime() + 2)

    connect(system)
  end
end
