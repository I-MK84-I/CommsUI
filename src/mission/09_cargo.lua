-- The Cargo window: one window for any cargo system. This part shows the cargo. The next ones each connect a cargo
-- system: MOOSE CTLD, Foothold and the standalone CTLD. A mission maker's own handling uses CommsUI.cargo.add.
do
  CommsUI.cargo = {}

  local report, once = Tools.report, Tools.once
  local handlers, windowMade = {}, false
  local TROOPS, CRATES, NEARBY, ABOARD = 1, 2, 3, 4   -- the tabs
  local PAGE = { load = CRATES, pickUp = NEARBY, build = NEARBY, unload = ABOARD }
  local MANY = 10                                     -- more crates than this are shown in groups
  local opened = {}                                   -- which group a player has open, by player id
  local BUTTON = { load = "Load", pickUp = "Load", build = "Build", unload = "Unload" }

  -- An error in one cargo system must not stop the others
  local function try(handler, what, ...)
    if not handler[what] then return nil end
    local result = { pcall(handler[what], ...) }
    if not result[1] then
      once("PROBLEM in " .. handler.name .. ", " .. what .. ": " .. tostring(result[2]))
      return false, "Something went wrong on the server."
    end
    return result[2], result[3]
  end

  -- The aircraft this player sits in
  local function seat(player)
    player.unit = CommsUI.unit(player)
    return player.unit ~= nil
  end

  -- Remembers an answer until the clock moves on or somebody does something. One list asks the same question for every line
  local remembered, at = {}, -1
  local function forget() remembered = {} end
  local function remember(what, unit, ask)
    local now = timer.getTime()
    if now ~= at then remembered, at = {}, now end
    local key = what .. unit:getName()
    if not remembered[key] then remembered[key] = { ask() } end
    return unpack(remembered[key])
  end

  local function kilos(value)
    local text, times = string.format("%.0f", value), 1
    while times > 0 do text, times = text:gsub("^(-?%d+)(%d%d%d)", "%1,%2") end
    return text .. " kg"
  end

  local function forPlayer(player)
    local list = {}
    for _, handler in ipairs(handlers) do
      if not handler.side or handler.side == player.side then list[#list + 1] = handler end
    end
    return list
  end

  local function addRows(rows, handler, items, action)
    for _, item in ipairs(type(items) == "table" and items or {}) do
      local does = item.action or action
      local details = { item.name .. (item.note and ": " .. item.note or "") }
      if item.weight then details[2] = "Weight: " .. kilos(item.weight) .. (item.each and " for each crate" or "") end
      rows[#rows + 1] = {
        id = (handler.number .. does .. ":" .. tostring(item.id)):sub(1, 60), page = does == "load" and item.troops and TROOPS or PAGE[does],
        extra = does == "build", name = item.name, type = item.type or handler.name, amount = item.amount or "", weight = item.weight and kilos(item.weight) or "-",
        details = details, handler = handler, item = item, does = does,
      }
    end
  end

  -- A long list of crates becomes a list of groups. Choosing one shows what is in it, with a way back on top
  local function inGroups(player, rows)
    local crates, others, names, groups = 0, {}, {}, {}
    for _, row in ipairs(rows) do
      if row.page == CRATES then
        crates = crates + 1
        if not groups[row.type] then groups[row.type] = {}; names[#names + 1] = row.type end
        table.insert(groups[row.type], row)
      else others[#others + 1] = row end
    end
    if crates <= MANY or #names < 2 then opened[player.id] = nil return rows end
    local open = opened[player.id]
    if open and groups[open] then
      others[#others + 1] = { id = "back", page = CRATES, extra = true, group = false, name = "Back to all groups", type = open, amount = "", weight = "", details = { "You are looking at: " .. open } }
      for _, row in ipairs(groups[open]) do others[#others + 1] = row end
      return others
    end
    opened[player.id] = nil
    for _, name in ipairs(names) do
      local list = groups[name]
      if #list == 1 then others[#others + 1] = list[1] else
        local some = {}
        for i = 1, math.min(4, #list) do some[i] = list[i].name end
        others[#others + 1] = { id = ("group:" .. name):sub(1, 60), page = CRATES, group = name, name = name, type = "Group", amount = #list .. " kinds", weight = "",
          details = { name .. ": " .. table.concat(some, ", ") .. (#list > 4 and " and more" or "") } }
      end
    end
    return others
  end

  local function rowsFor(player)
    local rows = {}
    if not seat(player) then return rows end
    for _, handler in ipairs(forPlayer(player)) do
      addRows(rows, handler, try(handler, "available", player), "load")
      addRows(rows, handler, try(handler, "nearby", player), "pickUp")
      addRows(rows, handler, try(handler, "onBoard", player), "unload")
    end
    return inGroups(player, rows)
  end

  local function statusFor(player)
    if not seat(player) then return "Take a pilot seat in an aircraft to use cargo." end
    local weight, parts, any = 0, {}, false
    for _, handler in ipairs(forPlayer(player)) do
      local items = try(handler, "onBoard", player)
      for _, item in ipairs(type(items) == "table" and items or {}) do weight, any = weight + (item.total or item.weight or 0), true end
      local text = try(handler, "status", player)
      if text then parts[#parts + 1] = text end
    end
    table.insert(parts, 1, any and "On board: " .. kilos(weight) or "Nothing on board")
    return table.concat(parts, "     ")
  end

  local function makeWindow()
    if windowMade then return end
    windowMade = true
    CommsUI.window{
      id = "cargo", title = "CARGO", refresh = 2, detailLines = 2,
      pages = { "Troops", "Crates", "Nearby", "On board" },
      columns = {
        { id = "name",   title = "Cargo",  width = 40 },
        { id = "type",   title = "Type",   width = 24 },
        { id = "amount", title = "Amount", width = 14, middle = true },
        { id = "weight", title = "Weight", width = 14, middle = true },
      },
      rows = rowsFor, status = statusFor,
      buttons = { {
        id = "do",
        text = function(_, row) if row.group == false then return "All groups" elseif row.group then return "Open" end return row.item.button or BUTTON[row.does] end,
        check = function(player, row)
          if not seat(player) then return false, "Take a pilot seat first." end
          if row.group ~= nil then return true end
          if not row.handler[row.does] then return false, "This cargo system cannot do that." end
          if not row.handler.check then return true end
          local ok, why = try(row.handler, "check", player, row.does, row.item)
          return ok == true, why
        end,
        action = function(player, row)
          if not seat(player) then return false, "Take a pilot seat first." end
          if row.group ~= nil then
            opened[player.id] = row.group or nil
            return row.group and "This is what is in " .. row.group .. "." or "All groups."
          end
          local ok, text = try(row.handler, row.does, player, row.item)
          forget()
          report(player.name .. ", " .. row.does .. " '" .. row.item.name .. "' (" .. row.handler.name .. "): " .. tostring(ok) .. " " .. tostring(text or ""))
          if not ok then return false, text or "It did not work." end
          return text or "Done."
        end,
      } },
    }
  end

  local function add(handler)
    local function need(ok, text) if not ok then error("[CommsUI] " .. text, 3) end end
    need(type(handler) == "table", "CommsUI.cargo.add needs a table")
    need(type(handler.name) == "string", "Your cargo handling needs a name")
    for _, one in ipairs({ "available", "onBoard", "load", "unload" }) do
      need(type(handler[one]) == "function", "'" .. handler.name .. "' needs a function called '" .. one .. "'")
    end
    handlers[#handlers + 1] = handler
    handler.number = #handlers
    makeWindow()
    report("'" .. handler.name .. "' is connected")
  end
  CommsUI.cargo.add = add

  -- The number of crates in one set of this cargo. Nil when no cargo system knows it. The second value is true when that is certain
  function Cargo.needs(name, side)
    local certain = #handlers > 0
    for _, handler in ipairs(handlers) do
      if not handler.side or handler.side == side then
        if not handler.needs then certain = false else
          local count = try(handler, "needs", tostring(name):lower())
          if count then return count, true end
        end
      end
    end
    return nil, certain
  end
  function Cargo.isConnected() return #handlers > 0 end

  ---- For the parts that connect a cargo system
  local function missing(object, names)
    local list = {}
    for _, name in ipairs(names) do if type(object[name]) ~= "function" then list[#list + 1] = name end end
    return #list > 0 and table.concat(list, ", ") or nil
  end

  local function count(t) local n = 0 for _ in pairs(t or {}) do n = n + 1 end return n end

  -- Puts equal things together: { name = { list of them } }, in order of name
  local function group(list, nameOf)
    local names, groups = {}, {}
    for _, one in ipairs(list) do
      local name = nameOf(one)
      if not groups[name] then groups[name] = {}; names[#names + 1] = name end
      table.insert(groups[name], one)
    end
    table.sort(names)
    return names, groups
  end

  -- Why a hover is not good enough, and what would be. Heights in metres, lowest is left out when there is none
  local function notHovering(tooHigh, tooFast, lowest, highest)
    if not tooHigh and not tooFast then return "Land first." end
    local feet = function(metres) return string.format("%.0f", metres * 3.2808) end
    local height = lowest and "Hover at " .. feet(lowest) .. " to " .. feet(highest) .. " ft" or "Hover below " .. feet(highest) .. " ft"
    if tooHigh and tooFast then return "Too high and too fast. " .. height .. ", slower than 4 knots, or land." end
    return tooHigh and "Too high. " .. height .. ", or land." or "Too fast. Hover slower than 4 knots, or land."
  end

  local SEE_MESSAGE = "The cargo script refused. See its message at the top right."

  Cargo.add, Cargo.try, Cargo.forPlayer, Cargo.remember, Cargo.kilos = add, try, forPlayer, remember, kilos
  Cargo.missing, Cargo.count, Cargo.group, Cargo.SEE_MESSAGE = missing, count, group, SEE_MESSAGE
  Cargo.notHovering = notHovering
end
