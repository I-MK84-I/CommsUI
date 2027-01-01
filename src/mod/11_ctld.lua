-- The CTLD window, for servers whose CTLD puts its entries in the F10 menu. The server needs nothing from us.
-- Left: CTLD's own menu. Right: the part that is open. DCS's menu is open only while we read or choose, and
-- closes again after a short rest, so CTLD's messages keep their normal place on the screen.
do
  local REST_AFTER = 2                           -- seconds without a choice before DCS's menu is closed
  -- state: resting (DCS's menu is closed), opening, finding, moving, ready or sent
  local state, at, s = "resting", 0, nil
  local menu, view, path = {}, {}, {}            -- left side, right side, and the names that lead to the right side
  local left, right = 1, 1                       -- the chosen rows
  local want, target, pick, askedAt              -- what we are doing: go to a page, and perhaps choose something there
  local here, page, before, after                -- where DCS's menu is: names below CTLD, or nil when not in CTLD
  local ctldName, place, inside, tried = nil, nil, nil, {}
  local steps, restarts, retries, again, idle, readAt = 0, 0, 0, false, 0, 0
  local sentAt, last                             -- on the wheel: when a choice was sent, and the page to open again
  local REOPEN = 60                              -- for so many seconds

  local isMenu = Menu.isMenu
  local function plain(name) return (name:gsub("%.%.%.$", "")) end
  local function copy(list) local new = {} for i, name in ipairs(list) do new[i] = name end return new end
  local function message(text) s.display:setLines("message", { text or "" }) end

  -- CTLD can show stock behind a name, and that number changes after each use
  local function withoutCount(name) return (plain(name):gsub("%s*%[[%d%s/%-]*%]", ""):gsub("%s*%(%d+/%d+%)", "")) end
  local function findItem(name)
    local found
    for _, item in ipairs(page.items) do if item.name == name then return item end end
    for _, item in ipairs(page.items) do
      if isMenu(item) == (name:sub(-3) == "...") and withoutCount(item.name) == withoutCount(name) then
        if found then return nil end             -- two could be meant, so choose neither
        found = item
      end
    end
    return found
  end

  local function findCtld()
    local found
    for _, item in ipairs(page.items) do
      if item.name == "CTLD..." then return item end
      if isMenu(item) and item.name:upper():find("CTLD", 1, true) then found = found or item end
    end
    return found
  end

  -- Some missions put CTLD one level down, for example in a "Logistics" menu. Only menus with such a name
  -- are opened to look for it, so nothing unrelated is ever chosen.
  local PLACES = { "logist", "logíst", "lojist", "cargo", "transport", "Логист", "логист", "后勤", "後勤", "物流", "물류", "군수", "兵站" }
  local function likelyPlace()
    local found
    for _, item in ipairs(page.items) do
      if isMenu(item) and not tried[item.name] then
        if item.name == place then return item end
        for _, word in ipairs(PLACES) do
          if item.name:lower():find(word, 1, true) then found = found or item end
        end
      end
    end
    return found
  end

  -- DCS goes back to a page above CTLD when CTLD rebuilds its menu
  local function isAbove()
    for _, item in ipairs(page.items) do
      if item.name == ctldName or place and item.name == place then return true end
    end
    return false
  end

  -- The wheel shows one page at a time. While we are on our way to another page, nothing can be chosen
  local function wheelReady() return not want and not sentAt and state ~= "sent" end
  local function drawWheel()
    local items, d = {}, s.display
    for i, item in ipairs(#path > 0 and view or menu) do items[i] = { number = item.number, item.name, opens = isMenu(item) } end
    d.ready, d.first, d.place = wheelReady(), #path == 0, "CTLD/" .. table.concat(path, "/")
    d.title = #path > 0 and plain(path[#path]) or "CTLD"
    d:setItems("items", items)
  end

  local function draw()
    if s.wheel then return drawWheel() end
    local deep, a, b, words = #path > 0, {}, {}, {}
    for i, item in ipairs(menu) do
      a[i] = { number = deep and 0 or item.number, plain(item.name) }
      if deep and item.name == path[1] then left = i end
    end
    if deep then
      for i, item in ipairs(view) do b[i] = { number = item.number, isMenu(item) and plain(item.name) .. "  >" or item.name } end
      for i, name in ipairs(path) do words[i] = plain(name) end
    end
    left, right = math.max(1, math.min(left, #a)), math.max(1, math.min(right, #b))
    s.display:setItems("menu", a, left)
    s.display:setItems("items", b, right)
    s.display:setLines("where", { deep and table.concat(words, "  >  ") or #a > 0 and "Choose on the left." or "" })
    s.display:setButton("back", "Back", deep or Windows.fromList)
    s.display:setButton("close", "Close", true)
  end

  local function send(number, newState)
    before, at, state = page and page.signature or "", now(), newState or "moving"
    Menu.choose(number)
  end

  local function rest(text)
    want, pick, state, here = false, nil, "resting", nil
    Menu.close()
    if text then message(text) end
  end
  local function nothing(text)
    menu, view, path = {}, {}, {}
    draw()
    rest(text)
  end

  -- One step from the page DCS shows now towards the page we want
  local function step()
    if here and restarts < 3 and isAbove() then
      Log.once("DCS went back above CTLD, so it is found again")
      restarts, here, inside, tried = restarts + 1, nil, nil, {}
    end
    if not here then
      local item = findCtld()
      if item then
        here, ctldName, place = {}, item.name, inside
        return send(item.number)
      end
      if inside then                             -- not in here: go back and try the next likely menu
        tried[inside], inside = true, nil
        return send(11)
      end
      item = likelyPlace()
      if item then
        inside = item.name
        Log.once("Looking for CTLD in '" .. inside .. "'")
        return send(item.number)
      end
      Log.once("No CTLD in this menu: " .. Menu.words(page))
      return nothing("No CTLD menu here. It needs a CTLD server and a transport aircraft.")
    end
    if #here == 0 then menu = page.items end
    for i, name in ipairs(here) do
      if target[i] ~= name then
        here[#here] = nil
        return send(11)
      end
    end
    local gone
    if #here < #target then
      local item = findItem(target[#here + 1])
      if item and isMenu(item) then
        target[#here + 1] = item.name
        here[#here + 1] = item.name
        return send(item.number)
      end
      gone = target[#here + 1]
    elseif pick then
      local item = findItem(pick)
      if item and not isMenu(item) then
        Log.write("CTLD: chosen " .. item.name)
        if #here > 0 then view = page.items end
        pick, want = nil, false
        send(item.number, "sent")
        sentAt = s.wheel and now() or nil
        if sentAt then last = { path = copy(here), at = now() } end
        draw()
        return message("Sent: " .. item.name)
      end
      gone = pick
    end
    -- Arrived, or as far as the menu goes
    path, view = copy(here), #here > 0 and page.items or {}
    state, want, pick, idle, readAt, right = "ready", false, nil, now(), now(), 1
    Log.write("CTLD page [" .. table.concat(path, " > ") .. "]: " .. Menu.words(page))
    draw()
    message(gone and "'" .. plain(gone) .. "' is no longer there." or #page.items == 0 and "Nothing here right now." or "")
  end

  -- Goes to a page of CTLD's menu and, if asked, chooses one entry there
  local function go(newTarget, newPick)
    if want or state == "sent" then return end
    target, pick, want, askedAt, restarts, retries = newTarget, newPick, true, now(), 0, 0
    message(newPick and "Sending..." or "Reading...")
    if state == "ready" then page = Menu.read() or page; step() end
  end

  local function startOpening(byItself)
    state, at, here, page, steps, after, inside, tried, again = "opening", now(), nil, nil, 0, nil, nil, {}, byItself
    if not byItself then Menu.open() end
  end

  local function frame()
    local waited = now() - at
    if state == "resting" then
      if not want then return end
      if not Menu.busy() then startOpening(false)
      elseif now() - askedAt > 3 then rest("DCS's menu is busy. Please try again.") end
    elseif state == "opening" then
      if Menu.isOpen then
        state, at, waited = "finding", now(), 0
        Capture.raise()
      elseif again and waited > 0.5 then startOpening(false)
      elseif waited > 1.5 then
        Log.write("PROBLEM: DCS did not open its menu for the CTLD window")
        rest("DCS did not open its menu. Use your aircraft's own radio button.")
      end
    end
    if state == "finding" then
      local found = Menu.look()
      if found then
        page = found
        if page.byNumber[11] and steps < 6 then steps, after = steps + 1, "finding"; send(11)
        elseif page.byNumber[10] then send(10)
        else nothing("This server has no F10 items for you right now.") end
      elseif waited > 1.5 then
        Log.write("PROBLEM: the words of DCS's menu were not found")
        rest("The menu could not be read. Please use the normal radio menu.")
      end
    elseif state == "moving" then
      local new = Menu.read()
      if not new then
        if waited > 1.5 then rest("The menu could not be read. Please try again.") end
        return
      end
      if new.signature == before and waited < 0.7 then return end
      page = new
      if after then state, after, at = after, nil, now() else step() end
    elseif state == "ready" then
      if now() - idle > REST_AFTER then return rest() end
      if now() - readAt < 0.25 then return end
      readAt = now()
      local new = Menu.read()
      if not new or new.signature == page.signature then return end
      page = new
      if isAbove() then go(copy(path))
      else
        if #here == 0 then menu = page.items else view = page.items end
        draw()
      end
    elseif state == "sent" and waited > 1 then rest() end
  end

  -- DCS's menu closed: after a choice, after our rest, or because something else closed it
  local function menuClosed()
    if state == "opening" or state == "resting" then return end
    if want and retries < 2 then                 -- in the middle of something: DCS may open it again by itself, else we do
      retries = retries + 1
      Log.write("DCS's menu closed too early, so trying again")
      return startOpening(true)
    end
    local broken = want
    want, pick, state, here = false, nil, "resting", nil
    if broken then message("DCS closed its menu. Please choose again.") end
  end

  -- DCS's menu opened. True when it was the player. The first time in a mission DCS reports it as opened twice.
  local firstOpenedAt
  local function menuOpened()
    firstOpenedAt = firstOpenedAt or now()
    if state ~= "resting" or Menu.isClosing() then return false end
    if now() - firstOpenedAt < 2 then rest(); return false end
    return true
  end

  ---- What the player does
  local function chooseIn(list, index)
    local item = (list == "menu" and menu or view)[index]
    if not item then return end
    if list == "menu" then left = index else right = index end
    local way = list == "menu" and {} or copy(path)
    if isMenu(item) then way[#way + 1] = item.name; go(way) else draw(); go(way, item.name) end
  end

  local function goBack()
    if #path == 0 then return Windows.backToList() end
    if want then return end
    local way = copy(path)
    way[#way] = nil
    if #way > 0 then return go(way) end
    path, view = way, {}                         -- the left side is already on the screen
    draw()
    message("")
  end

  -- The wheel: its key was pressed in the middle
  local function leave()
    if sentAt or want and now() - askedAt < 1.5 then return end
    if #path > 0 then goBack() elseif not Windows.backToList() then Windows.close("Back") end
  end

  -- The wheel closes after a choice, so that the pilot sees where the aircraft is
  local function wheelFrame()
    frame()
    if Windows.open() ~= s then return end
    if sentAt and now() - sentAt > 1 then return Windows.close("item sent") end
    if s.display.ready ~= wheelReady() then draw() end
    s.display:follow()
  end

  local function onKey(means)
    if s.wheel and s.display:key(means) then return end
    local id = #path > 0 and "items" or "menu"
    local items, chosen = id == "menu" and menu or view, id == "menu" and left or right
    if means == "next" or means == "previous" then
      if #items > 0 then
        chosen = (chosen - 1 + (means == "next" and 1 or -1)) % #items + 1
        if id == "menu" then left = chosen else right = chosen end
        draw()
      end
    elseif means == "select" then chooseIn(id, chosen)
    elseif means == 12 or means == "return" and #path == 0 and not Windows.fromList then Windows.close("Close")
    elseif means == 11 or means == "return" then goBack()
    else
      for i, item in ipairs(items) do if item.number == means then return chooseIn(id, i) end end
    end
  end

  local screens = {}
  local function build(wheelSize)
    local function list(id, title, share) return { id = id, visibleRows = 10, columns = { { id = "key", title = "", share = share, colour = "muted" }, { id = 1, title = title, share = 100 - share } } } end
    local screen = { id = "cargo", usesMenu = true, frame = frame, key = onKey, draw = draw, menuClosed = menuClosed, menuOpened = menuOpened,
      opening = function() return state == "opening" end,
      closed = function() want = false end }
    if wheelSize then
      screen.wheel, screen.temporary, screen.frame = true, true, wheelFrame
      screen.event = function(event, value)
        if event == "chosen" then chooseIn(#path > 0 and "items" or "menu", value) elseif value == "leave" then leave() end
      end
      screen.display = Wheel.new("CTLD", 0, wheelSize, function(...) safely("the wheel", screen.event, ...) end)
      return screen
    end
    screen.event = function(event, value, id)
      if event == "chosen" then chooseIn(id, value) elseif event == "pressed" and value == "back" then goBack() end
    end
    screen.display = Display.new({ title = "CTLD", width = 860, parts = {
      { type = "text", id = "where", lines = 1, colour = "muted" },
      { type = "pair", share = 38, left = list("menu", "CTLD", 15), right = list("items", "Entries", 9) },
      { type = "text", id = "message", lines = 1, colour = "accent" },
      { type = "buttons", id = "buttons", items = { { id = "back", text = "Back", key = 11 }, { id = "close", text = "Close", key = 12 } } },
    } }, function(...) safely("a window event", Windows.listen, ...) end)
    return screen
  end

  function Ctld.show()
    local wheelSize = Wheel.use("ctld")
    screens[wheelSize or 0] = screens[wheelSize or 0] or build(wheelSize)
    s = screens[wheelSize or 0]
    local way = wheelSize and last and now() - last.at < REOPEN and copy(last.path) or {}
    state, want, path, menu, view, here, left, right, sentAt, last = "resting", false, {}, {}, {}, nil, 1, 1, nil, nil
    Windows.show(s)
    go(way)
  end

  function Ctld.newMission() firstOpenedAt, last = nil, nil end
end
