-- What DCS tells us. None of these return a value, so other mods are not affected.
do
  local running, isServer, playing = false, false, false
  local callbacks = {}

  local function startPlaying()
    playing = safely("getting ready", Player.start) == true
  end

  function callbacks.onSimulationStart()
    if running then callbacks.onSimulationStop() end
    Log.newMission()
    isServer = Link.isServer()
    Log.write("")
    Log.write("=== Mission started: " .. tostring(Api.getMissionName()) .. " ===")
    Log.write(Link.solo() and "Single player" or isServer and "This is the server" or "This is a player")
    if not Link.ready and not Link.solo() then return Log.write("ERROR: DCS's message system is not available: " .. tostring(Link.problem)) end
    running, playing = true, false
    Link.reset()
    if isServer then safely("starting the server's part", Server.start) end
    if not isServer or Link.solo() then startPlaying() end
  end

  -- Somebody who hosts from their own PC becomes a player when they take a slot
  local lastLook = 0
  local function lookForHost()
    if playing or not isServer or Link.solo() or now() - lastLook < 1 then return end
    lastLook = now()
    if (tonumber(net.get_player_info(Link.serverId(), "side")) or 0) ~= 0 then startPlaying() end
  end

  function callbacks.onSimulationFrame()
    if not running then return end
    if isServer then safely("the server's work", Server.frame); safely("looking for a host", lookForHost) end
    safely("messages on this PC", Link.frame)
    if playing then safely("the player's work", Player.frame) end
  end

  function callbacks.onSimulationStop()
    if not running then return end
    running = false
    if playing then safely("cleaning up", Player.stop) end
    playing = false
    Log.write("=== Mission stopped ===")
  end

  function callbacks.onPlayerChangeSlot(id)
    if playing and id == net.get_my_player_id() then safely("a change of slot", Windows.slotChanged) end
  end
  function callbacks.onShowChatAll()  if playing then safely("chat", Windows.chat, "all") end end
  function callbacks.onShowChatTeam() if playing then safely("chat", Windows.chat, "team") end end
  function callbacks.onShowChatRead() if playing then safely("chat", Windows.chat, nil) end end
  function callbacks.onShowRadioMenu(height)
    if playing then safely("the radio menu", Windows.radioMenu, (tonumber(height) or 0) > 0) end
  end

  Link.listen()
  Api.setUserCallbacks(callbacks)
  Log.write("CommsUI " .. VERSION .. " by MK84 loaded on " .. os.date("%Y-%m-%d"))
end
