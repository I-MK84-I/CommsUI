-- Windows for players. Mission makers describe them, and the rest of this file does the work.
do
  local windows, windowOrder = {}, {}
  local players, leftCalls = {}, {}          -- players by number
  local outbox, dirty = {}, {}               -- messages for the server hook to collect, and windows that changed
  local FIELD, RECORD = "\31", "\30"
  local ROWS_PER_MESSAGE, MAX_ROWS, MAX_WINDOWS = 40, 500, 20

  local function report(text) env.info("[CommsUI] " .. text) end
  Tools.report = report

  -- Runs a mission maker's function. A mistake in it is reported, and the rest goes on.
  local function guarded(what, fn, ...)
    local result = { pcall(fn, ...) }
    if not result[1] then report("PROBLEM in " .. what .. ": " .. tostring(result[2])); return false end
    return true, result[2], result[3]
  end

  -- Turns tables into text (JSON). Control characters are always escaped.
  local function encode(value)
    local kind = type(value)
    if kind == "string" then
      return '"' .. value:gsub('[%c"\\\127]', function(c) return string.format("\\u%04x", c:byte()) end) .. '"'
    elseif kind == "number" or kind == "boolean" then return tostring(value)
    elseif kind == "table" then
      local parts = {}
      if #value > 0 or next(value) == nil then
        for i, item in ipairs(value) do parts[i] = encode(item) end
        return "[" .. table.concat(parts, ",") .. "]"
      end
      for key, item in pairs(value) do parts[#parts + 1] = encode(tostring(key)) .. ":" .. encode(item) end
      table.sort(parts)
      return "{" .. table.concat(parts, ",") .. "}"
    end
    return "null"
  end

  local function send(player, message) outbox[#outbox + 1] = player.id .. FIELD .. encode(message) end
  local function facts(player) return { id = player.id, name = player.name, side = player.side } end
  local function cleanName(name) return (tostring(name or ""):gsub("%c", " "):sub(1, 60)) end

  ---------------------------------------------------------------------------
  -- Describing windows
  ---------------------------------------------------------------------------
  local KNOWN = { id = 1, title = 1, columns = 1, rows = 1, pages = 1, status = 1, refresh = 1, buttons = 1, detailLines = 1 }
  local KNOWN_BUTTON = { id = 1, text = 1, check = 1, confirm = 1, action = 1 }

  function CommsUI.window(w)
    local function need(ok, text) if not ok then error("[CommsUI] " .. text, 3) end end
    need(type(w) == "table", "CommsUI.window needs a table")
    need(type(w.id) == "string" and w.id:match("^[%w_%-]+$") and #w.id <= 40, "A window needs an id made of letters, numbers, - or _")
    local name = "Window '" .. w.id .. "'"
    need(w.id ~= "list" and w.id ~= "f10" and w.id ~= "radio" and w.id ~= "crew" and w.id ~= "ctld", name .. ": this id is used by CommsUI itself, please choose another")
    need(not windows[w.id], name .. " already exists")
    need(#windowOrder < MAX_WINDOWS, "A mission can have at most " .. MAX_WINDOWS .. " windows")
    for setting in pairs(w) do need(KNOWN[setting], name .. ": there is no setting called '" .. tostring(setting) .. "'") end
    need(type(w.title) == "string", name .. " needs a title")
    need(type(w.columns) == "table" and #w.columns >= 1 and #w.columns <= 7, name .. " needs 1 to 7 columns")
    for i, column in ipairs(w.columns) do
      need(type(column) == "table" and type(column.id) == "string" and type(column.title) == "string", name .. ": column " .. i .. " needs an id and a title")
    end
    need(type(w.rows) == "function", name .. " needs a 'rows' function")
    need(w.pages == nil or type(w.pages) == "table" and #w.pages <= 7, name .. ": 'pages' must be a list of at most 7 names")
    need(w.status == nil or type(w.status) == "function", name .. ": 'status' must be a function")
    need(w.refresh == nil or type(w.refresh) == "number" and w.refresh >= 1, name .. ": 'refresh' must be a number of seconds, 1 or more")
    need(w.buttons == nil or type(w.buttons) == "table" and #w.buttons <= 3, name .. ": 'buttons' must be a list of at most 3 buttons")
    for i, button in ipairs(w.buttons or {}) do
      need(type(button) == "table" and type(button.id) == "string" and button.id:match("^[%w_%-]+$"), name .. ": button " .. i .. " needs an id")
      local which = name .. ": button '" .. button.id .. "'"
      for setting in pairs(button) do need(KNOWN_BUTTON[setting], which .. ": there is no setting called '" .. tostring(setting) .. "'") end
      need(type(button.text) == "string" or type(button.text) == "function", which .. " needs a text")
      need(type(button.action) == "function", which .. " has no action")
      need(button.check == nil or type(button.check) == "function", which .. ": 'check' must be a function")
      need(button.confirm == nil or type(button.confirm) == "string" or type(button.confirm) == "function", which .. ": 'confirm' must be a question or a function")
    end
    windows[w.id] = { id = w.id, title = w.title, columns = w.columns, rows = w.rows, pages = w.pages or {}, status = w.status,
      refresh = w.refresh, buttons = w.buttons or {}, detailLines = tonumber(w.detailLines) or 4 }
    windowOrder[#windowOrder + 1] = w.id
    report(name .. " is ready")
  end

  function CommsUI.update(id)
    if not windows[id] then return report("PROBLEM: CommsUI.update was called for unknown window '" .. tostring(id) .. "'") end
    dirty[id] = true
  end

  function CommsUI.onPlayerLeft(fn)
    if type(fn) ~= "function" then error("[CommsUI] CommsUI.onPlayerLeft needs a function", 2) end
    leftCalls[#leftCalls + 1] = fn
  end

  -- Two players with the same name both get nothing, so nobody can act for somebody else
  function CommsUI.unit(player)
    local found
    for _, unit in pairs(coalition.getPlayers(player.side) or {}) do
      if unit:isExist() and cleanName(unit:getPlayerName()) == player.name then
        if found then return nil end
        found = unit
      end
    end
    return found
  end

  function CommsUI.idOf(name, side)
    local found
    for id, player in pairs(players) do
      if player.name == name and player.side == side then
        if found then return nil end
        found = id
      end
    end
    return found
  end

  ---------------------------------------------------------------------------
  -- What one player sees
  ---------------------------------------------------------------------------
  local function buttonFor(w, button, player, row)
    local what = "window '" .. w.id .. "', button '" .. button.id .. "'"
    local function textOf(value, setting)
      if type(value) ~= "function" then return value end
      local ok, result = guarded(what .. ", " .. setting, value, facts(player), row)
      return ok and result or nil
    end
    local allowed, reason = true, nil
    if button.check then
      local ok, result, why = guarded(what .. ", check", button.check, facts(player), row)
      allowed, reason = ok and result == true, ok and why or "Something went wrong on the server."
    end
    local question = allowed and button.confirm and textOf(button.confirm, "confirm")
    return { text = tostring(textOf(button.text, "text") or button.id), on = allowed,
      why = not allowed and tostring(reason or "Not available.") or nil, sure = question and tostring(question) or nil }
  end

  local function rowsFor(w, player)
    local ok, rows = guarded("window '" .. w.id .. "', rows", w.rows, facts(player))
    return ok and type(rows) == "table" and rows or {}
  end

  local function describeRow(w, player, row)
    local cells, details, buttons = {}, {}, {}
    for i, column in ipairs(w.columns) do cells[i] = tostring(row[column.id] == nil and "" or row[column.id]) end
    for i, line in ipairs(type(row.details) == "table" and row.details or { row.details }) do details[i] = tostring(line) end
    for i, button in ipairs(w.buttons) do buttons[i] = buttonFor(w, button, player, row) end
    return { id = tostring(row.id), page = tonumber(row.page), extra = row.extra == true, cells = cells, details = details, buttons = buttons }
  end

  -- Sends everything the first time, and afterwards only what changed
  local function sendRows(w, player, everything)
    local view = player.open[w.id]
    if everything or not view then view, everything = { rows = {}, order = "" }, true end
    local order, changed, now = {}, {}, {}
    for i, row in ipairs(rowsFor(w, player)) do
      if i > MAX_ROWS then report("Window '" .. w.id .. "' shows only the first " .. MAX_ROWS .. " rows"); break end
      if type(row) ~= "table" or row.id == nil then report("PROBLEM: window '" .. w.id .. "', row " .. i .. " has no id")
      elseif now[tostring(row.id)] then report("PROBLEM: window '" .. w.id .. "' has two rows with the id '" .. tostring(row.id) .. "'")
      else
        local described = describeRow(w, player, row)
        local text = encode(described)
        order[#order + 1], now[described.id] = described.id, text
        if view.rows[described.id] ~= text then changed[#changed + 1] = described end
      end
    end
    local orderText, status = table.concat(order, FIELD), nil
    if w.status then
      local ok, text = guarded("window '" .. w.id .. "', status", w.status, facts(player))
      status = ok and text and tostring(text) or ""
    end
    player.open[w.id] = { rows = now, order = orderText, status = status }
    if not everything and #changed == 0 and orderText == view.order and status == view.status then return end
    local parts = math.max(1, math.ceil(#changed / ROWS_PER_MESSAGE))
    for part = 1, parts do
      local message = { k = "rows", w = w.id, fresh = everything and part == 1, last = part == parts, rows = {} }
      for i = (part - 1) * ROWS_PER_MESSAGE + 1, math.min(part * ROWS_PER_MESSAGE, #changed) do
        message.rows[#message.rows + 1] = changed[i]
      end
      if part == parts then message.order, message.status = order, status end
      send(player, message)
    end
  end

  -- Tells a player about the windows they do not know yet. "told" is how many they know.
  local function tellWindows(player)
    while player.told < #windowOrder do
      player.told = player.told + 1
      local w, columns = windows[windowOrder[player.told]], {}
      for i, column in ipairs(w.columns) do
        columns[i] = { title = column.title, width = tonumber(column.width) or 20, middle = column.middle == true, colours = column.colours or {} }
      end
      send(player, { k = "window", w = w.id, title = w.title, columns = columns, pages = w.pages, status = w.status ~= nil, buttons = #w.buttons, details = w.detailLines })
    end
  end

  ---------------------------------------------------------------------------
  -- What players ask for. Nothing they send is trusted: the row must be one this
  -- player can see now, and the button's own check runs again.
  ---------------------------------------------------------------------------
  local asks = {}

  function asks.ready(player)
    player.open, player.lastClick, player.lastReply, player.told = {}, 0, nil, 0
    tellWindows(player)
  end
  function asks.open(player, id) if windows[id] then sendRows(windows[id], player, true) end end
  function asks.close(player, id) player.open[id] = nil end

  local function runClick(player, id, rowId, buttonNumber)
    local w = windows[id]
    local button = w and w.buttons[tonumber(buttonNumber) or 0]
    if not button or not player.open[id] then return false, "That is not available." end
    local row
    for _, one in ipairs(rowsFor(w, player)) do
      if type(one) == "table" and tostring(one.id) == rowId then row = one; break end
    end
    if not row then return false, "That is no longer available." end
    local state = buttonFor(w, button, player, row)
    if not state.on then return false, state.why end
    local ok, result, text = guarded("window '" .. id .. "', button '" .. button.id .. "', action", button.action, facts(player), row)
    dirty[id] = true
    if not ok then return false, "Something went wrong on the server." end
    if result == false then return false, tostring(text or "Not available.") end
    return true, type(result) == "string" and result or "Done."
  end

  function asks.click(player, number, id, rowId, buttonNumber)
    number = tonumber(number) or 0
    if number == player.lastClick and player.lastReply then return send(player, player.lastReply) end   -- the same click again: answer, but do nothing
    if number <= player.lastClick then return end
    player.lastClick = number
    local ok, text = runClick(player, id, rowId, buttonNumber)
    player.lastReply = { k = "reply", c = number, ok = ok, text = text }
    report("Player " .. player.id .. ", window '" .. tostring(id) .. "', row '" .. tostring(rowId) .. "': " .. (ok and "accepted" or "refused") .. " - " .. text)
    if player.open[id] then sendRows(windows[id], player) end        -- the new state arrives before the answer
    send(player, player.lastReply)
  end

  ---------------------------------------------------------------------------
  -- The door used by the server hook. It passes one text in and gets one text back.
  -- The text arrives as plain hexadecimal digits, so nothing in it can run as code.
  ---------------------------------------------------------------------------
  local function newRoster(present)
    for id, player in pairs(players) do
      if not present[id] or present[id].side ~= player.side then
        for _, fn in ipairs(leftCalls) do guarded("onPlayerLeft", fn, facts(player)) end
      end
      if not present[id] then players[id] = nil end
    end
    for id, new in pairs(present) do
      local player = players[id]
      if not player then players[id] = { id = id, name = new.name, side = new.side, open = {}, lastClick = 0 }
      else
        if player.side ~= new.side then for window in pairs(player.open) do dirty[window] = true end end
        player.name, player.side = new.name, new.side
      end
    end
  end

  local records = {}
  function records.roster(fields)
    local present = {}
    for i = 2, #fields, 3 do
      local id = tonumber(fields[i])
      if id then present[id] = { name = fields[i + 1] or "", side = tonumber(fields[i + 2]) or 0 } end
    end
    newRoster(present)
  end
  -- Single player: DCS has no list of players, so the mission itself knows best
  function records.solo()
    local unit = world.getPlayer()
    if unit and unit:isExist() then newRoster({ [1] = { name = cleanName(unit:getPlayerName()), side = unit:getCoalition() } })
    elseif not players[1] then newRoster({ [1] = { name = "", side = 0 } }) end
  end
  function records.warn(fields)
    local player = players[tonumber(fields[2]) or 0]
    local unit = player and CommsUI.unit(player)
    if unit and trigger.action.outTextForUnit then guarded("a warning", trigger.action.outTextForUnit, unit:getID(), tostring(fields[3]), 30) end
  end

  function CommsUI.identify()
    return "CUIV" .. FIELD .. CommsUI.protocol .. FIELD .. CommsUI.version
  end

  function CommsUI.bridge(hex)
    local text = hex:gsub("%x%x", function(pair) return string.char(tonumber(pair, 16)) end)
    for record in text:gmatch("[^" .. RECORD .. "]+") do
      local fields = {}
      for field in (record .. FIELD):gmatch("(.-)" .. FIELD) do fields[#fields + 1] = field end
      if records[fields[1]] then guarded("the list of players", records[fields[1]], fields)
      else
        local player, ask = players[tonumber(fields[2]) or 0], asks[fields[1]]
        if player and ask and (player.told or fields[1] == "ready") then guarded("a player's request", ask, player, unpack(fields, 3)) end
      end
    end
    for _, player in pairs(players) do
      if player.told then tellWindows(player) end                    -- a script may add a window after the player joined
    end
    local now = timer.getTime()
    for id, w in pairs(windows) do
      if w.refresh and now >= (w.nextLook or 0) then w.nextLook, dirty[id] = now + w.refresh, true end
    end
    local changed = dirty
    dirty = {}
    for id in pairs(changed) do
      for _, player in pairs(players) do
        if player.open[id] then sendRows(windows[id], player) end
      end
    end
    local batch, size = {}, 0
    while outbox[1] and size < 60000 do
      size = size + #outbox[1]
      batch[#batch + 1] = table.remove(outbox, 1)
    end
    return "CUI1" .. RECORD .. table.concat(batch, RECORD)
  end

  report("version " .. CommsUI.version .. " by MK84 loaded")
end
