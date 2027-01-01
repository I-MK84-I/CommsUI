-- DCS's own radio menu. Our F10, Radio, Ground Crew and CTLD windows let it do the work: we open it, keep
-- it out of sight, read its words and choose its items. Opened by the player, it works as always.
do
  local ui = Display.toolkit
  local COMMAND = 179                            -- opens the menu; used only if DCS does not tell us the number
  local root                                     -- DCS's menu window, while it is hidden behind ours
  local closing, late, leftHidden
  Menu.isOpen, Menu.changedAt = false, 0

  local CHILDREN = { Window = { "WindowGetWidgetCount", "WindowGetWidget" }, Panel = { "PanelGetWidgetCount", "PanelGetWidget" },
    ScrollPane = { "ScrollPaneGetWidgetCount", "ScrollPaneGetWidget" } }

  local function collect(widget, texts, depth, counter)
    if not widget or depth > 8 or counter.used > 300 then return end
    if depth > 1 and ui.gui.WidgetGetVisible(widget) == false then return end    -- DCS keeps a second, hidden menu here
    counter.used = counter.used + 1
    local text = ui.gui.WidgetGetText(widget)
    if type(text) == "string" and text ~= "" then texts[#texts + 1] = text end
    local reader = CHILDREN[tostring(ui.gui.WidgetGetTypeName(widget))]
    if reader and ui.gui[reader[1]] then
      for i = 0, (ui.gui[reader[1]](widget) or 0) - 1 do collect(ui.gui[reader[2]](widget, i), texts, depth + 1, counter) end
    end
  end

  -- A page: items 1 to 10 in order, every entry by number, the other words, and a text that changes with the page
  local function readFrom(window)
    local texts = {}
    collect(window, texts, 1, { used = 0 })
    local page, all = { items = {}, byNumber = {}, others = {} }, {}
    for _, text in ipairs(texts) do
      local number, name = text:match("^F(%d+)%.%s*(.-)%s*$")
      number = tonumber(number)
      if number and not page.byNumber[number] then
        page.byNumber[number] = name
        all[#all + 1] = number .. name
        if number <= 10 then page.items[#page.items + 1] = { number = number, name = name } end
      elseif not number then page.others[#page.others + 1] = text end
    end
    if #all == 0 then return nil end
    table.sort(page.items, function(a, b) return a.number < b.number end)
    table.sort(all)
    page.signature = table.concat(all, "|")
    return page
  end

  -- DCS draws its menu in the top right corner. How low depends on the messages beside it. Some mods move it, for
  -- example to the middle on a very wide screen. So if it is not in the corner, the rest of the screen is searched.
  local movedTo, searchedAt                      -- where a moved menu was found, and the last search
  local function windowAt(x, y, seen)
    local widget = ui.gui.FindWidgetAtScreenPoint(math.floor(x), math.floor(y))
    local window = widget and (ui.gui.WidgetGetRoot(widget) or widget)
    if not window or seen and seen[window] then return nil end
    if seen then seen[window] = true end
    return window, readFrom(window)
  end

  local function searchScreen(size, width, height)
    if searchedAt and now() - searchedAt < 0.1 then return nil end
    searchedAt = now()
    local seen = {}                              -- each window is read once
    local function try(x, y)
      local window, page = windowAt(x, y, seen)
      if page and page.byNumber[12] then         -- DCS's menu always has F12, so a mission's text is not taken for it
        if not movedTo then Log.write(string.format("DCS's menu is not in its usual corner, but at %d, %d of %d x %d", x, y, width, height)) end
        movedTo = { x = x, y = y }
        return window
      end
    end
    local found = movedTo and try(movedTo.x, movedTo.y)
    local y = 40 * size
    while not found and y < height do
      local x = width - 60 * size
      while not found and x > 0 do found = try(x, y); x = x - 120 * size end
      y = y + 60 * size
    end
    return found
  end

  local function find()
    local width, height = ui.gui.GetWindowSize()
    local options = safely("reading the size of DCS's texts", Api.getUserOptions)
    local size = tonumber(asTable(asTable(options).graphics).messagesFontScale) or 1
    for _, s in ipairs({ size, size * 1.75 }) do
      for _, y in ipairs({ 50, 72, 30, 90, 110, 140, 200, 300 }) do
        local window, page = windowAt(width - 240 * s, 14 + (y - 14) * s)
        if page then return window end
      end
    end
    return searchScreen(math.max(0.5, size), width, height)
  end

  -- DCS's menu window can be gone, for example when the player leaves the aircraft. Then it is never touched again.
  local function touch(what, fn, ...)
    local result, ok = safely(what, fn, ...)
    if not ok then root = nil; Menu.lost = true end
    return result
  end
  local function hide() if root then touch("hiding DCS's menu", ui.gui.WidgetSetOpacity, root, 0) end end
  local function showAgain()
    if root then safely("putting DCS's menu back", ui.gui.WidgetSetOpacity, root, 1) end
    root = nil
  end

  function Menu.isMenu(item) return item.name:sub(-3) == "..." or item.name:sub(-2) == ">>" end      -- ">>": the airfield you are at
  function Menu.words(page)                      -- a page in one line, for the log
    local names = {}
    for i, item in ipairs(page.items) do names[i] = "F" .. item.number .. " " .. item.name end
    return table.concat(names, ", ")
  end

  -- There are two ways to open the menu. DCS's own command works on the ground, and in some aircraft in the air. The
  -- aircraft's radio switch works in the air. If one does not open it, the other is tried.
  local opening                                  -- the way that was used, when, and whether there is another
  local WAYS = {
    command = function()
      local actions = ui.Input and ui.Input.getEnvTable().Actions or {}
      safely("opening DCS's menu", function()
        Export.LoSetCommand(actions.iCommandToggleCommandMenu or actions.ICommandToggleCommandMenu or COMMAND)
      end)
      return true
    end,
    switch = function() return Radios.pressSwitch() end,
  }
  local function inTheAir()
    local ok, height = pcall(function() return Export.LoGetAltitudeAboveGroundLevel() end)
    return ok and (tonumber(height) or 0) > 8
  end

  Menu.inTheAir = inTheAir

  -- groundFirst: the ground crew can only be reached with DCS's own command
  function Menu.open(groundFirst)
    local first, second = "command", "switch"
    if not groundFirst and inTheAir() then first, second = second, first end
    if not WAYS[first]() then first, second = second, nil; WAYS[first]() end
    opening = { way = first, other = second, at = now() }
  end

  local function checkOpening()
    if not opening then return end
    if Menu.isOpen then
      Log.once("DCS's menu opened with " .. (opening.way == "switch" and "the aircraft's radio switch" or "DCS's own command"))
      opening = nil
    elseif now() - opening.at > 0.5 then
      local other = opening.other
      opening = other and WAYS[other]() and { way = other, at = now() } or nil
    end
  end

  -- Finds DCS's menu the first time, and hides it as soon as it has been found
  function Menu.look()
    root = root or find()
    local page = root and touch("reading DCS's menu", readFrom, root)
    if page then hide() end
    return page
  end
  function Menu.read() return root and touch("reading DCS's menu", readFrom, root) or nil end
  function Menu.choose(number) Api.RCD_selectMenuItem(number) end

  function Menu.close()
    if not Menu.isOpen or closing then return end
    closing = now()
    safely("closing DCS's menu", Api.RCD_selectMenuItem, 12)
  end
  function Menu.isOurs() return closing ~= nil or late ~= nil end      -- it opens because of us, and will be closed again
  function Menu.isClosing() return closing ~= nil end
  function Menu.busy() return Menu.isOpen or closing ~= nil or root ~= nil or late ~= nil or now() - Menu.changedAt < 0.15 end

  -- Our window has closed. "keep": the player opened DCS's menu, so leave it open and visible.
  -- "early": it closed so quickly that DCS's menu is still on its way.
  function Menu.leave(keep, early)
    opening = nil
    if keep then showAgain()
    elseif Menu.isOpen then Menu.close()
    else
      if early then late = now() end
      showAgain()
    end
  end

  function Menu.changed(open) Menu.isOpen, Menu.changedAt = open, now() end

  -- Returns true when DCS's menu is closed for certain
  function Menu.frame(inUse)
    checkOpening()
    if Menu.isOpen and root and inUse then hide() end
    if late then
      if Menu.isOpen and not inUse then late = nil; Menu.close()
      elseif inUse or now() - late > 0.5 then late = nil end
    end
    if not Menu.isOpen then
      if now() - Menu.changedAt <= 0.1 then return false end
      closing = nil
      showAgain()
      return true
    end
    if closing and now() - closing > 1.5 then
      closing = nil
      Log.write("NOTE: DCS's menu did not close when asked")
      showAgain()
    elseif leftHidden and not inUse then         -- after a mission that ended with our window open
      leftHidden = nil
      local window = find()
      if window then ui.gui.WidgetSetOpacity(window, 1) end
    end
    return false
  end

  -- The mission ends. DCS is removing its menu, so that window is not touched again.
  function Menu.abandon()
    leftHidden = root ~= nil or leftHidden
    root, closing, late, opening = nil, nil, nil, nil
    Menu.isOpen, Menu.changedAt, Menu.lost = false, 0, false
  end
end
