-- Opens and closes windows, and passes keys to the one that is open.
-- A screen is one thing that can be open: { id, display, key(means), event(event, value, list), closed() }.
-- One that works with DCS's own menu also has usesMenu, frame(), menuOpened(), menuClosed() and opening().
-- Windows are kept once built, because removing one can crash DCS.
do
  local current, listener                      -- the open screen, and the invisible window that hears our keys
  local openKeys, insideKeys, keysText, knownFiles = {}, {}, nil, nil
  local chatOpen, chatKind, chatClosedAt, releaseAt = false, nil, nil, nil
  local lastToggle, lastFileCheck, openNext = 0, 0, nil
  local places, placesFile = nil, lfs.writedir() .. "Config\\CommsUI-windows.lua"
  local takeOver, wantOwn, asked, passUntil = false, nil, nil, 0          -- the comms key, see Windows.radioMenu
  local comms, unreadable = { ours = 0, own = 0 }, {}
  Windows.labels = {}                          -- the name of each key, by what it does

  function Windows.open() return current end

  ---- Where the player left each window
  local function restorePlace(screen)
    places = places or Files.load(placesFile) or {}
    local place, d = places[screen.id], screen.display
    if d.placed or type(place) ~= "table" or type(place.x) ~= "number" or type(place.y) ~= "number" then return end
    d.placed = true
    safely("placing a window", function()
      local screenW, screenH = Display.toolkit.gui.GetWindowSize()
      if place.screen ~= screenW .. "x" .. screenH then return end
      d.window:setPosition(math.max(0, math.min(place.x, screenW - d.width)), math.max(0, math.min(place.y, screenH - d.height)))
    end)
  end

  local function rememberPlace(screen)
    if screen.temporary then return end
    safely("remembering a window's place", function()
      local x, y = screen.display.window:getPosition()
      local screenW, screenH = Display.toolkit.gui.GetWindowSize()
      local old = places[screen.id]
      if old and old.x == x and old.y == y or not old and screen.x == x and screen.y == y then return end
      places[screen.id] = { x = x, y = y, screen = screenW .. "x" .. screenH }
      local lines, ids = {}, {}
      for id in pairs(places) do ids[#ids + 1] = tostring(id) end
      table.sort(ids)
      for _, id in ipairs(ids) do
        local p = places[id]
        lines[#lines + 1] = string.format("  [%q] = { x = %d, y = %d, screen = %q },", id, tonumber(p.x) or 0, tonumber(p.y) or 0, tostring(p.screen))
      end
      Files.save(placesFile, "-- Where your CommsUI windows are. Delete this file to put them back in the middle.\nreturn {\n" .. table.concat(lines, "\n") .. "\n}\n")
    end)
  end

  ---- Keys
  local function onKey(means, label)
    if not current or chatOpen then return end
    Log.once("Key or button " .. label .. " works, meaning " .. tostring(means))
    if Keys.windowFor[means] then Windows.toggle(Keys.windowFor[means]) else current.key(means) end
  end

  -- Makes a window listen to the player's radio menu keys
  local function bind(display)
    if display.keysText == keysText then return end
    for _, one in ipairs(display.bound or {}) do
      safely("releasing a key", function() display.window:removeHotKeyCallback(one.hotKey, one.fn) end)
    end
    display.keysText, display.bound, display.labels = keysText, {}, Windows.labels
    for _, key in ipairs(insideKeys) do
      local fn = function() safely("key " .. key.label, onKey, key.means, key.label) end
      display.bound[#display.bound + 1] = { hotKey = key.hotKey, fn = fn }
      safely("listening for " .. key.label, function() display.window:addHotKeyCallback(key.hotKey, fn) end)
    end
  end

  function Windows.readKeys()
    knownFiles = Keys.fingerprint()
    local keys, buttons = Keys.read()
    for _, one in ipairs(openKeys) do safely("releasing a key", function() listener:removeHotKeyCallback(one.hotKey, one.fn) end) end
    openKeys, insideKeys, Windows.labels = {}, {}, {}
    local text, openButtons = {}, {}
    for _, key in ipairs(keys) do
      local which = Keys.windowFor[key.means]
      if which then
        local fn = function() safely("opening or closing", Windows.toggle, which) end
        openKeys[#openKeys + 1] = { hotKey = key.hotKey, fn = fn }
        safely("listening for " .. key.label, function() listener:addHotKeyCallback(key.hotKey, fn) end)
      else insideKeys[#insideKeys + 1] = key end
    end
    for _, button in ipairs(buttons) do
      if Keys.windowFor[button.means] then openButtons[#openButtons + 1] = button end
    end
    for _, group in ipairs({ keys, buttons }) do
      for _, one in ipairs(group) do
        text[#text + 1] = tostring(one.means) .. "=" .. one.label
        Windows.labels[one.means] = Windows.labels[one.means] or one.label
      end
    end
    keysText = table.concat(text, ", ")
    Log.once("Keys and buttons: " .. keysText)
    Capture.use(insideKeys, buttons, openButtons)
  end

  -- The name of the key that opens a window, for messages
  function Windows.keyFor(id)
    for _, one in ipairs(Keys.OPEN) do
      if one.window == id then return Windows.labels[one.means] end
    end
  end

  ---- Opening and closing
  function Windows.show(screen)
    if current then Windows.close("another window opening") end
    current, releaseAt = screen, nil
    bind(screen.display)
    screen.x, screen.y = screen.display.window:getPosition()
    restorePlace(screen)
    if screen.draw then screen.draw() end
    screen.display:setVisible(true)
    if not chatOpen then Capture.take() end
  end

  -- playersMenu: the player opened DCS's own menu, so it stays open
  function Windows.close(how, playersMenu)
    local screen = current
    if not screen then return end
    current = nil
    rememberPlace(screen)
    screen.display:setVisible(false)
    releaseAt = now() + 0.4                    -- let the player lift the key first, so DCS never sees it
    if screen.closed then screen.closed() end
    if screen.usesMenu then Menu.leave(playersMenu, screen.opening()) end
    Log.write("Closed '" .. screen.id .. "': " .. tostring(how))
  end

  -- What a window tells us about the mouse
  function Windows.listen(event, value, list)
    if not current then return end
    if chatOpen then chatOpen, chatClosedAt = false, nil; Capture.take() end      -- clicking our window means chat is finished
    Log.once("Mouse: '" .. event .. "' works")
    if event == "pressed" and value == "close" then Windows.close("Close") else current.event(event, value, list) end
  end

  function Windows.toggle(which)
    local t = now()
    if not Player.active() or chatOpen or t - lastToggle < 0.3 then return end
    lastToggle = t
    if which == "unload" then return Player.unloadAll() end      -- works with any window open, or none
    if current and current.wheel and current.id == which then return current.display:press() end      -- the same key chooses
    if current then
      local same = current.id == which or current.standsFor == which
      Windows.close("its key")
      if same then return end
    end
    if Menu.busy() then                          -- DCS's radio menu uses the same keys, so it must be closed first
      Menu.close()
      openNext = { which = which, at = t }
      return
    end
    Player.show(which)
  end

  -- A window that was opened from the list goes back there from its first page. Returns false for any other.
  Windows.fromList = false
  function Windows.backToList()
    if not Windows.fromList then return false end
    Windows.fromList = false
    Windows.close("Back to the list")
    if Menu.busy() then openNext = { which = "list", at = now() } else Player.show("list") end
    return true
  end

  ---- A small message. It closes with Back, Close or Select, with its own key, or by itself.
  local notice
  function Windows.message(which, title, first, second)
    if not notice then
      notice = { id = "message", temporary = true }
      notice.display = Display.new({ title = "", width = 560, parts = { { type = "text", id = "text", lines = 2 },
        { type = "buttons", id = "buttons", items = { { id = "close", text = "Close", key = 12 } } } } },
        function(...) safely("a window event", Windows.listen, ...) end)
      notice.event = function() end
      notice.key = function(means)
        if means == "return" or means == "select" or means == 11 or means == 12 then Windows.close("Back") end
      end
      notice.draw = function()
        notice.display.window:setText(notice.title)
        notice.display:setLines("text", { notice.first, notice.second or "" })
        notice.display:setButton("close", "Close", true)
      end
    end
    notice.standsFor, notice.title, notice.first, notice.second, notice.until_ = which, title:upper(), first, second, now() + 8
    Log.write("Message: " .. first .. " " .. (second or ""))
    Windows.show(notice)
  end

  ---- What DCS tells us
  -- Chat opens for typing with one of two keys. The same key again closes it.
  function Windows.chat(kind)
    if kind and chatOpen and chatKind == kind then kind = nil end
    chatKind = kind
    if (kind ~= nil) == chatOpen then return end
    chatOpen = kind ~= nil
    if not chatOpen then chatClosedAt = now() end
  end

  function Windows.radioMenu(open)
    if open == Menu.isOpen then return end
    Menu.changed(open)
    if not open then return end
    if current then
      if current.usesMenu and not current.menuOpened() then return end    -- we opened it ourselves
      Windows.close("the DCS radio menu opening", true)
      releaseAt = nil
      Capture.giveBack()
    end
    if Menu.isOurs() or openNext or chatOpen or not Player.takesComms() or unreadable[Radios.aircraft() or ""] then return end
    if now() < passUntil then
      passUntil = 0
      comms.own = comms.own + 1
      return Log.write("The comms key opened DCS's own menu, in " .. tostring(Radios.aircraft()))
    end
    takeOver = true
  end

  ---- The comms key opens our Radio window, if the server wants that. Our window takes over the menu that the player
  ---- opened, so it has the radio of that key. Pressed again within 2 seconds, the key opens DCS's own menu.
  function Windows.letThrough(seconds) passUntil = now() + seconds end

  local function pressAgain()
    wantOwn, asked = nil, nil
    Display.showStrip({ "Press the comms key once more for DCS's own menu." }, 6)
  end

  -- The same key again: DCS has closed its menu, so open it once more and leave it alone
  function Windows.ownMenu()
    Windows.close("the comms key again")
    wantOwn = now()
    Windows.letThrough(10)                       -- if we cannot open it, the next press does
    if Menu.inTheAir() and not Radios.knowsSwitch() then pressAgain() end
  end

  -- Our window cannot read the menu in this aircraft, so the player gets it back, and keeps it from now on
  function Windows.handBack()
    unreadable[Radios.aircraft() or ""] = true
    Windows.close("it could not be read", true)
    releaseAt = nil
    Capture.giveBack()
  end

  local function commsFrame()
    if takeOver then
      takeOver = false
      if Menu.isOpen and not current and not Menu.isOurs() then
        Windows.fromList = false
        comms.ours = comms.ours + 1
        MenuWindow.show("radio", true)
        if comms.ours == 1 then Display.showStrip({ "On this server the comms key opens CommsUI. Press it twice for DCS's own menu." }, 6) end
      end
    end
    if wantOwn and (current or now() - wantOwn > 2) then wantOwn = nil
    elseif wantOwn and not Menu.busy() then
      wantOwn, releaseAt = nil, nil
      Capture.giveBack()
      Menu.open()
      asked = now()
    elseif asked and (Menu.isOpen or current) then asked = nil
    elseif asked and now() - asked > 1.2 then pressAgain() end
  end

  function Windows.commsSummary()
    if comms.ours + comms.own > 0 then Log.write("Comms key: opened CommsUI " .. comms.ours .. " times, and DCS's own menu " .. comms.own .. " times") end
    comms, unreadable = { ours = 0, own = 0 }, {}
  end

  ---- Leaving the aircraft
  -- DCS removes the cockpit with its radios and its menu. Nothing of it may be touched after that, so this is
  -- checked first in every frame.
  local plane, panel
  local function cockpitNow()
    local _, id = pcall(function() return Export.LoGetPlayerPlaneId() end)
    local ok, device = pcall(function() return Export.GetDevice(0) end)
    return type(id) ~= "string" and tonumber(id) or 0, ok and device ~= nil and type(device) ~= "number"
  end

  local function leaveCockpit(why)
    if current and current.usesMenu or Menu.busy() then Log.write("The cockpit is gone (" .. why .. "), so its radios and menu are left alone") end
    Menu.abandon()
    Radios.forget()
    if current and current.usesMenu then Windows.close("leaving the aircraft") end
    Menu.abandon()
    Radios.forget()
    openNext, takeOver, wantOwn, asked = nil, false, nil, nil
  end

  local function checkCockpit()
    local id, has = cockpitNow()
    local before, had = plane, panel
    plane, panel = id, has
    if before == nil then return end
    if id ~= before then leaveCockpit("another aircraft, or none")
    elseif had and not has then leaveCockpit("its devices are gone")
    elseif Menu.lost then leaveCockpit("DCS's menu window is gone") end
  end

  -- DCS tells that this player changes or releases a slot. The aircraft may still be there for a moment.
  function Windows.slotChanged()
    checkCockpit()
    if current and current.usesMenu then Windows.close("changing the slot") end
  end

  function Windows.start()
    if listener then Display.showThrough(listener, true) return true end
    if not Display.load() then return false end
    listener = Display.listener()
    Display.showThrough(listener, true)
    Windows.readKeys()
    return true
  end

  function Windows.frame()
    local t = now()
    checkCockpit()
    if chatClosedAt and t > chatClosedAt + 0.2 then      -- after DCS has finished closing chat
      chatClosedAt = nil
      Capture.giveBack()
      if current then Capture.take() end
    end
    if current then
      if not chatOpen then Capture.keepOnTop() end
      Capture.readInside(function(item) onKey(item.means, item.label) end)
      if current and current.frame then current.frame() end
      if current and current == notice and t >= notice.until_ then Windows.close("its time being up") end
    elseif not chatOpen then
      Capture.readOpen(function(item) if Keys.windowFor[item.means] then Windows.toggle(Keys.windowFor[item.means]) end end)
    end
    if releaseAt and t >= releaseAt and not chatOpen then releaseAt = nil; Capture.giveBack() end
    Display.stripFrame()
    Radios.frame()
    if Menu.frame(current ~= nil and current.usesMenu == true) and current and current.usesMenu then current.menuClosed() end
    if not current and not releaseAt and not Menu.isOpen and not chatOpen then Capture.keepListening() end
    commsFrame()
    if openNext then
      if current or t - openNext.at > 2 then openNext = nil
      elseif not Menu.busy() then
        local which = openNext.which
        openNext = nil
        Player.show(which)
      end
    end
    if not current and t - lastFileCheck > 2 then
      lastFileCheck = t
      if Keys.fingerprint() ~= knownFiles then Log.write("The keys were changed"); Windows.readKeys() end
    end
  end

  function Windows.stop()
    Menu.abandon()
    Radios.forget()
    if current then Windows.close("the mission ending") end
    Display.hideStrip()
    Menu.abandon()
    chatOpen, chatKind, chatClosedAt, releaseAt, openNext = false, nil, nil, nil, nil
    plane, panel, takeOver, wantOwn, asked, passUntil = nil, nil, false, nil, nil, 0
    if listener then
      Capture.stop()
      Display.showThrough(listener, false)       -- see Display.showThrough: DCS may close after this
    end
  end
end
