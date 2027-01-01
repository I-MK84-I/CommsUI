-- Messages between server and players, through DCS's own message system.
-- When both are the same PC (single player, or a player who hosts), messages take a short cut.
do
  local found, RPC = pcall(require, "RPC")
  Link.ready = found and type(RPC) == "table" and type(RPC.method) == "table" and type(RPC.sendEvent) == "function"
  local here = {}                          -- messages that stay on this PC

  function Link.solo() return not Api.isMultiplayer() end
  function Link.isServer() return Link.solo() or Api.isServer() end
  function Link.serverId() return Link.solo() and 1 or net.get_server_id() end

  function Link.toPlayer(id, message)
    if id == Link.serverId() then here[#here + 1] = { to = "player", text = message }
    else safely("sending to a player", RPC.sendEvent, id, CHANNEL, message) end
  end

  function Link.toServer(message)
    local text = net.lua2json(message)
    if Link.isServer() then here[#here + 1] = { to = "server", text = text }
    else safely("sending to the server", RPC.sendEvent, net.get_server_id(), CHANNEL, text) end
  end

  local function received(sender, text)
    if Link.isServer() then safely("a player's message", Server.receive, sender, text)
    else safely("a server message", Player.receive, sender, text) end
  end

  function Link.listen()
    if Link.ready then RPC.method[CHANNEL] = function(sender, text) received(sender, text); return true end end
  end

  function Link.frame()
    local waiting = here
    if #waiting == 0 then return end
    here = {}
    for _, one in ipairs(waiting) do
      if one.to == "server" then safely("the player's message", Server.receive, Link.serverId(), one.text)
      else safely("the server's message", Player.receive, Link.serverId(), one.text) end
    end
  end

  function Link.reset() here = {} end
  Link.problem = not Link.ready and tostring(RPC) or nil
end
