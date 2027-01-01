-- The F10, Radio and Ground Crew windows. Each shows one page of DCS's own menu at a time. They work on any server.
do
  -- first(page): which item leads from DCS's first page to ours. Without it, the first page is ours.
  -- stay: an answer can lead to another page, so the window closes only when DCS closes its menu.
  local KINDS = {
    f10   = { title = "F10 MENU", first = function(page) return page.byNumber[10] and 10 end,
              empty = "This server has no F10 items for you right now." },
    radio = { title = "RADIO", stay = true },
    crew  = { title = "GROUND CREW", stay = true, first = function(page)
                for _, item in ipairs(page.items) do if Menu.isMenu(item) and item.name:lower():find("ground crew", 1, true) then return item.number end end
                for _, item in ipairs(page.items) do if item.number == 8 and Menu.isMenu(item) then return 8 end end    -- other languages
              end, empty = "The ground crew is not available right now. Are you on the ground?" },
  }
  local screens = {}
  -- state: opening, finding (DCS's first page), waiting (for a new page), shown, sent, empty or failed
  local s, kind, state, at, page, depth, steps, after, before, readAt, chosen, chosenName, sentAt, starting
  local adoptedAt, picked                        -- DCS's menu was opened by the player's comms key, and whether something was chosen since
  local AGAIN = 2                                -- seconds in which the same key goes back to DCS's own menu

  local function message(text) s.display:setLines("message", { text or "" }) end
  local function canGoBack()
    if state ~= "shown" then return false end
    if not kind.first then return page.byNumber[11] ~= nil end
    return depth > 1
  end

  local function atTop() return depth <= 1 and state ~= "sent" and not canGoBack() end

  local function draw()
    s.display.ready, s.display.first = state == "shown", depth <= 1      -- for the wheel
    local items = {}
    for i, item in ipairs(page and page.items or {}) do
      items[i] = { number = item.number, item.name, opens = Menu.isMenu(item) }
      if chosenName and item.name == chosenName then chosen = i end        -- keep the same item if the server changed the order
    end
    chosen = math.max(1, math.min(chosen, #items))
    chosenName = items[chosen] and items[chosen][1]
    s.display:setItems("items", items, chosen)
    s.display:setButton("back", "Back", canGoBack() or Windows.fromList and atTop())
    s.display:setButton("close", "Close", true)
  end

  local function send(number, newState)
    before, at, state = page and page.signature or "", now(), newState
    Menu.choose(number)
  end

  local function choose(index)
    local item = page and page.items[index]
    if state ~= "shown" or not item then return end
    -- The server may have changed the page a moment ago, so look for the item by its name
    local fresh = Menu.read()
    if not fresh or fresh.byNumber[item.number] ~= item.name then
      local moved
      for _, one in ipairs(fresh and fresh.items or {}) do if one.name == item.name then moved = one end end
      Log.write("The page changed just before choosing '" .. item.name .. "': " .. (moved and "found it again" or "it is gone"))
      page = fresh or page
      if not moved then draw(); return message("That item is no longer there.") end
      item = moved
    end
    chosen, chosenName, picked = 1, nil, true
    Log.write("Chosen: F" .. item.number .. " " .. item.name)
    if Menu.isMenu(item) then depth = depth + 1; send(item.number, "waiting")
    else send(item.number, "sent"); sentAt = now(); message("Sent: " .. item.name) end
    draw()
  end

  local function goBack()
    if atTop() then return Windows.backToList() end
    if not canGoBack() then return end
    depth, chosen, chosenName = depth - 1, 1, nil
    send(11, "waiting")
    draw()
  end

  -- The wheel: its key was pressed in the middle
  local function leave()
    if canGoBack() then goBack()
    elseif state ~= "sent" and state ~= "waiting" and not Windows.backToList() then Windows.close("Back") end
  end

  local function opened()                        -- DCS's first page is open and read
    if page.byNumber[11] and steps < 6 then      -- DCS sometimes opens where it was last time: go up first
      steps, after = steps + 1, "finding"
      return send(11, "waiting")
    end
    if not kind.first then before, at, state, depth, starting = "", now(), "waiting", 1, true; return end
    local number = kind.first(page)
    if number then depth = 1; return send(number, "waiting") end
    state, page = "empty", nil
    message(kind.empty)
    draw()
  end

  local function frame()
    local waited = now() - at
    if state == "opening" then
      if Menu.isOpen then
        state, at, waited = "finding", now(), 0
        Capture.raise()
      elseif waited > 1.5 then
        state = "failed"
        Log.write("PROBLEM: DCS did not open its menu. Export of own aircraft allowed here: " .. tostring(safely("asking what the server allows", function() return Export.LoIsOwnshipExportAllowed() end)))
        message("DCS did not open its menu. Use your aircraft's own radio button.")
      end
    end
    if state == "finding" then
      local found = Menu.look()
      if found then page = found; opened()
      elseif waited > 1.5 then
        state = "failed"
        Log.write("PROBLEM: the words of DCS's menu were not found")
        if adoptedAt then return Windows.handBack() end
        message("The menu could not be read. Please use the normal radio menu.")
      end
    elseif state == "waiting" or state == "shown" then
      if state == "shown" and now() - readAt < 0.25 then return end
      readAt = now()
      local new = Menu.read()
      if not new then return end
      if state == "waiting" then
        if new.signature == before and waited < 0.7 then return end
        if after then state, after, at = after, nil, now(); return end
        state = "shown"
        Log.write("Page: " .. Menu.words(new))
        message("")
      elseif new.signature == page.signature then return end
      page = new
      draw()
      if starting then
        starting = nil
        Radios.start({ display = s.display, message = message, ready = function() return state == "shown" end, heading = function()
          local words, now_ = {}, Menu.read()
          for _, text in ipairs(now_ and now_.others or {}) do words[text] = true end
          return words
        end }, adoptedAt ~= nil)
      end
    elseif state == "sent" and kind.stay then
      -- For example after calling a tower. DCS closes its menu when it is done.
      local new = waited > 0.15 and Menu.isOpen and not Menu.isClosing() and Menu.read()
      if new and (new.signature ~= before or waited > 1) then
        if kind.first and not new.byNumber[11] then return Windows.close("item sent") end      -- back at DCS's first page
        page, state, readAt = new, "shown", now()
        draw()
      end
    elseif state == "sent" and waited > 1 then Windows.close("item sent") end
  end

  local function onKey(means)
    local count = page and #page.items or 0
    if s.wheel and s.display:key(means) then return end
    if s.id == "radio" and not s.wheel and state == "shown" and Radios.key(means, chosen <= 1 or count == 0) then return end
    if means == "next" or means == "previous" then
      if count > 0 then chosen, chosenName = (chosen - 1 + (means == "next" and 1 or -1)) % count + 1, nil; draw() end
    elseif means == "select" then choose(chosen)
    elseif means == "return" and not canGoBack() and not Windows.fromList or means == 12 then Windows.close("Close")
    elseif means == "return" or means == 11 then goBack()
    else
      for i, item in ipairs(page and page.items or {}) do if item.number == means then return choose(i) end end
    end
  end

  local function build(id, radios, wheelSize)
    local screen = { id = id, usesMenu = true, key = onKey }
    local parts = {
      { type = "list", id = "items", visibleRows = 10, columns = { { id = "key", title = "", share = 16, colour = "muted" }, { id = 1, title = "Item", share = 84 } } },
      { type = "text", id = "message", lines = 1, colour = "accent" },
      { type = "buttons", id = "buttons", items = { { id = "back", text = "Back", key = 11 }, { id = "close", text = "Close", key = 12 } } },
    }
    if radios > 0 then table.insert(parts, 1, { type = "tiles", count = radios }) end
    screen.frame = function()
      frame()
      if id == "radio" then Radios.windowFrame() end
      if screen.wheel and Windows.open() == screen then screen.display:follow() end
    end
    screen.event = function(event, value)
      if event == "tile" then Radios.choose(value)
      elseif event == "chosen" then choose(value)
      elseif event == "pressed" and value == "back" then goBack()
      elseif value == "leave" then leave() end
    end
    screen.opening = function() return state == "opening" end
    screen.menuOpened = function() return false end
    screen.menuClosed = function()
      if adoptedAt and not picked and now() - adoptedAt <= AGAIN then return Windows.ownMenu() end
      if state ~= "opening" and state ~= "failed" then Windows.close(state == "sent" and "item sent" or "DCS's menu closing") end
    end
    screen.closed = function()
      if adoptedAt and not picked and Menu.isOpen then Windows.letThrough(AGAIN) end      -- closed at once with F12: the same wish
      if id == "radio" then Radios.closed(sentAt and now() - sentAt < 4) end
    end
    if wheelSize then
      screen.wheel, screen.temporary = true, true      -- it always opens in the middle of the screen
      screen.display = Wheel.new(KINDS[id].title, radios, wheelSize, function(...) safely("the wheel", screen.event, ...) end)
    else
      screen.display = Display.new({ title = KINDS[id].title, width = math.max(460, radios * 140), parts = parts }, function(...) safely("a window event", Windows.listen, ...) end)
    end
    return screen
  end

  -- adopt: DCS's menu is open already. Then it is always the list, because the comms key cannot choose on a wheel
  function MenuWindow.show(id, adopt)
    local count = id == "radio" and Radios.find() or 0
    local wheelSize = not adopt and Wheel.use(id) or nil
    local name = id .. count .. (wheelSize and "wheel" .. wheelSize or "")
    screens[name] = screens[name] or build(id, count, wheelSize)
    s, kind = screens[name], KINDS[id]
    state, at, page, depth, steps, after, readAt, chosen, chosenName, sentAt, starting = "opening", now(), nil, 0, 0, nil, 0, 1, nil, nil, nil
    adoptedAt, picked = adopt and now() or nil, false
    draw()
    message("Reading the menu...")
    Windows.show(s)
    draw()                                       -- again, now that the names of the keys are known
    if not adopt then Menu.open(id == "crew") end
  end
end
