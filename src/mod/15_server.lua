-- The server's side. Carries messages between the mission and the players, and checks who has the mod.
do
  local FIELD, RECORD = Mission.FIELD, Mission.RECORD
  local FILE = lfs.writedir() .. "Config\\CommsUI-server.lua"
  local STANDARD = { playersWithoutMod = "kick", playersWithOldVersion = "warn", waitSeconds = 30, download = "", commsKeyOpensCommsUI = false }
  local settings = STANDARD
  local clients, queue, lastRoster, lastPoll, lastLook = {}, {}, 0, 0, -100
  local rosterText, missionReady, problem, advice

  ---------------------------------------------------------------------------
  -- Settings, in Config\CommsUI-server.lua. The file is made on the first run of a multiplayer server.
  ---------------------------------------------------------------------------
  local function writeSettings(all)
    return Files.save(FILE, string.format([[
-- CommsUI settings for this server. Changes count from the next mission start.
-- The first two can be "nothing", "warn" or "kick". They are only used in missions that use CommsUI.
return {
  -- What happens to players who do not have CommsUI.
  playersWithoutMod = %q,

  -- What happens to players whose CommsUI is older than the one on this server, or does not match it.
  playersWithOldVersion = %q,

  -- How long a player may sit in an aircraft before the server decides that CommsUI is missing.
  waitSeconds = %d,

  -- Where players can get it. Shown in the message to them. For example "discord.gg/yourserver"
  download = %q,

  -- true: the key that opens DCS's comms menu opens the Radio window of CommsUI instead. Pressed again within
  -- 2 seconds, it opens DCS's own menu. false: the key works as always.
  commsKeyOpensCommsUI = %s,
}
]], all.playersWithoutMod, all.playersWithOldVersion, all.waitSeconds, all.download, tostring(all.commsKeyOpensCommsUI)))
  end

  local function readSettings()
    settings = {}
    for name, value in pairs(STANDARD) do settings[name] = value end
    if Link.solo() then return end
    if lfs.attributes(FILE, "mode") ~= "file" then
      writeSettings(settings)
      Log.write("Made the settings file Config\\CommsUI-server.lua")
      return
    end
    -- After a mistake nobody is removed: a warning is the safe choice
    local found, mistake = Files.load(FILE), false
    if not found then
      settings.playersWithoutMod = "warn"
      return Log.write("PROBLEM: Config\\CommsUI-server.lua has a mistake in it. Players without CommsUI are only warned")
    end
    for _, name in ipairs({ "playersWithoutMod", "playersWithOldVersion" }) do
      local value = found[name]
      if value == "nothing" or value == "warn" or value == "kick" then settings[name] = value
      elseif value ~= nil then
        settings[name], mistake = "warn", true
        Log.write("PROBLEM: " .. name .. " must be \"nothing\", \"warn\" or \"kick\". \"warn\" is used")
      end
    end
    if type(found.waitSeconds) == "number" then settings.waitSeconds = math.floor(math.max(15, math.min(600, found.waitSeconds))) end
    if type(found.download) == "string" then settings.download = plainText(found.download, 80) end
    if type(found.commsKeyOpensCommsUI) == "boolean" then settings.commsKeyOpensCommsUI = found.commsKeyOpensCommsUI
    elseif found.commsKeyOpensCommsUI ~= nil then
      mistake = true
      Log.write("PROBLEM: commsKeyOpensCommsUI must be true or false, without quotes. false is used")
    end
    -- A file of an older version does not have every setting yet
    if found.playersWithoutMod and (found.playersWithOldVersion == nil or found.commsKeyOpensCommsUI == nil) and not mistake and writeSettings(settings) then
      Log.write("Added the new settings to Config\\CommsUI-server.lua. Your own choices are kept")
    end
    Log.write("Settings: players without the mod: " .. settings.playersWithoutMod .. ", after " .. settings.waitSeconds .. " seconds. Players with an older version: " .. settings.playersWithOldVersion
      .. (settings.commsKeyOpensCommsUI and ". The comms key opens CommsUI" or ""))
  end

  ---------------------------------------------------------------------------
  -- Who is here. The server itself counts as a player only when somebody flies on it.
  ---------------------------------------------------------------------------
  local function inSlot(id)
    local slot = net.get_player_info(id, "slot")
    return slot ~= nil and tostring(slot) ~= "" and (tonumber(net.get_player_info(id, "side")) or 0) ~= 0
  end

  local function updateRoster()
    local fields, present, own = { "roster" }, {}, Link.serverId()
    local ids = Link.solo() and { own } or net.get_player_list() or {}
    table.sort(ids)
    for _, id in ipairs(ids) do
      if id ~= own or Link.solo() or inSlot(id) then
        present[id] = true
        if Link.solo() then fields = { "solo" }
        else
          fields[#fields + 1] = tostring(id)
          fields[#fields + 1] = plainText(net.get_player_info(id, "name"), 60)
          fields[#fields + 1] = tostring(tonumber(net.get_player_info(id, "side")) or 0)
        end
        local client = clients[id]
        if not client then
          client = { tries = 0, lastHello = -100, allowance = 10, countedAt = now() }
          clients[id] = client
          Log.write("Player " .. id .. " is connected")
        end
        local seated = Link.solo() or inSlot(id)
        if seated and not client.seatedAt then client.seatedAt, client.tries, client.lastHello = now(), 0, -100
        elseif not seated then client.seatedAt = nil end
      end
    end
    for id in pairs(clients) do
      if not present[id] then clients[id] = nil; Log.write("Player " .. id .. " has left") end
    end
    local text = table.concat(fields, FIELD)
    if text ~= rosterText or Link.solo() then rosterText = text; table.insert(queue, 1, text) end
  end

  ---------------------------------------------------------------------------
  -- Players without the mod, or with an older version
  ---------------------------------------------------------------------------
  local function isOlder(version, than)
    local a, b = { version:match("^(%d+)%.(%d+)%.(%d+)") }, { than:match("^(%d+)%.(%d+)%.(%d+)") }
    for i = 1, 3 do
      local x, y = tonumber(a[i]), tonumber(b[i])
      if not x or not y then return false end
      if x ~= y then return x < y end
    end
    return false
  end

  local function dealWith(id, client, text, setting)
    local action = settings[setting]
    if client.dealt then return end
    client.dealt = true
    Log.write("Player " .. id .. ": " .. text .. " Action: " .. action)
    if id == Link.serverId() or action == "nothing" then return end
    if settings.download ~= "" then text = text .. " Download: " .. settings.download end
    if action == "kick" then safely("removing a player", net.kick, id, text)
    else
      safely("warning a player", net.send_chat_to, text, id)
      -- On the screen too, but not at once: other scripts often welcome a player there and would remove it
      client.screen = { text = text, at = math.max(now(), client.seatedAt + 30), times = 2 }
    end
  end

  local function greet()
    for id, client in pairs(clients) do
      if not client.ready then
        -- While a player loads or looks for a slot we ask slowly, and in an aircraft every 5 seconds
        local pause = client.seatedAt and 5 or 10
        if now() - client.lastHello >= pause and (client.tries < 30 or not client.seatedAt and now() - client.lastHello >= 30) then
          client.tries, client.lastHello = client.tries + 1, now()
          Link.toPlayer(id, net.lua2json({ k = "hello", version = VERSION, protocol = PROTOCOL, problem = problem, advice = advice, comms = settings.commsKeyOpensCommsUI or nil }))
        end
        if missionReady and client.seatedAt then
          local seated = now() - client.seatedAt
          if client.wrong and seated >= 5 then
            dealWith(id, client, "Your CommsUI is version " .. client.wrong .. ". This server uses version " .. VERSION .. ", so please install that one.", "playersWithOldVersion")
          elseif not client.wrong and seated >= settings.waitSeconds then
            dealWith(id, client, "This server uses CommsUI windows. Please install CommsUI " .. VERSION .. " to use them.", "playersWithoutMod")
          end
        end
      elseif client.old and missionReady and client.seatedAt and now() - client.seatedAt >= 5 then
        dealWith(id, client, "Your CommsUI is version " .. client.old .. ". This server uses the newer version " .. VERSION .. ". Please update it.", "playersWithOldVersion")
      end
      local screen = client.screen
      if screen and client.seatedAt and now() >= screen.at then
        queue[#queue + 1] = table.concat({ "warn", id, screen.text }, FIELD)
        screen.at, screen.times = now() + 60, screen.times - 1
        if screen.times == 0 then client.screen = nil end
      end
    end
  end

  ---------------------------------------------------------------------------
  -- What players send. The sender's number comes from DCS, never from the message.
  ---------------------------------------------------------------------------
  function Server.receive(sender, text)
    local client = clients[sender]
    if not client then return end
    local t = now()                              -- at most 10 requests a second for each player
    client.allowance = math.min(10, client.allowance + (t - client.countedAt) * 10)
    client.countedAt = t
    if client.allowance < 1 then return Log.once("Player " .. sender .. " sends too many requests. The extra ones are ignored") end
    client.allowance = client.allowance - 1
    if type(text) ~= "string" or #text > 600 then return Log.once("Ignored an oversized message from player " .. sender) end
    local ok, m = pcall(net.json2lua, text)
    if not ok or type(m) ~= "table" then return Log.once("Ignored a message from player " .. sender .. " that could not be read") end
    local function plain(value) return (tostring(value == nil and "" or value):gsub("%c", ""):sub(1, 60)) end
    local fields
    if m.k == "wrong" then
      if not client.ready and not client.wrong then
        client.wrong = plain(m.version):sub(1, 20)
        Log.write("Player " .. sender .. " has CommsUI " .. client.wrong .. ", which does not match")
      end
    elseif m.k == "ready" then
      if client.ready or not missionReady or tonumber(m.protocol) ~= PROTOCOL then return end
      client.ready, client.wrong = true, nil
      local version = plain(m.version):sub(1, 20)
      client.old = isOlder(version, VERSION) and version or nil
      Log.write("Player " .. sender .. " has CommsUI " .. version .. (client.old and ", which is older than the server's" or ""))
      fields = { "ready", sender }
    elseif not client.ready then return
    elseif m.k == "open" or m.k == "close" then fields = { m.k, sender, plain(m.w) }
    elseif m.k == "click" then fields = { "click", sender, plain(m.c), plain(m.w), plain(m.row), plain(m.button) } end
    if fields then queue[#queue + 1] = table.concat(fields, FIELD) end
  end

  local function deliver(answer)
    for record in answer:sub(5):gmatch("[^" .. RECORD .. "]+") do
      local id, text = record:match("^(%d+)" .. FIELD .. "(.*)$")
      if id and clients[tonumber(id)] then Link.toPlayer(tonumber(id), text) end
    end
  end

  -- Does this mission use CommsUI, and does its file match this server?
  local function identified(answer)
    local protocol, version = answer:match("^CUIV" .. FIELD .. "(%d+)" .. FIELD .. "(.+)$")
    if not protocol then return Log.once("This mission does not use CommsUI") end
    version = plainText(version, 20)
    if tonumber(protocol) == PROTOCOL then
      missionReady, problem, advice = true, nil, nil
      Log.write("This mission uses CommsUI " .. version)
    elseif not problem then
      problem = "This mission has CommsUI " .. version .. ", but the server has version " .. VERSION .. "."
      advice = "Please tell the server's owner."
      Log.write("PROBLEM: the mission's CommsUI-Mission.lua is version " .. version .. ", but this server has version " .. VERSION .. ". Use the same version for both")
    end
  end

  function Server.start()
    clients, queue, lastRoster, lastPoll, lastLook = {}, {}, 0, 0, -100
    rosterText, missionReady, problem, advice = nil, false, nil, nil
    Mission.reset()
    safely("reading the settings", readSettings)
  end

  function Server.frame()
    if not Mission.find() then
      if Link.solo() and Mission.unreachable() and not problem then
        problem, advice = "DCS does not let CommsUI reach the mission.", "Add the lines from README.txt to Config\\autoexec.cfg."
        clients[Link.serverId()] = { tries = 0, lastHello = -100, allowance = 10, countedAt = now(), seatedAt = now() }
        greet()
      end
      return
    end
    if Mission.busy() then return end
    local t = now()
    if not missionReady and t - lastLook > 3 then lastLook = t; Mission.who(identified); return end
    if not missionReady and not problem then return end
    if t - lastRoster > 1 then lastRoster = t; updateRoster(); greet() end
    if not missionReady then queue = {}; return end
    if #queue == 0 and t - lastPoll < 0.5 then return end
    lastPoll = t
    local records = {}
    while queue[1] and #records < 50 do records[#records + 1] = table.remove(queue, 1) end
    Mission.pass(records, deliver)
  end
end
