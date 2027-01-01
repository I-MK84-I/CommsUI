-- Takes the player's keys while a window is open, and gives them back afterwards.
-- DCS lets a script add a temporary layer of controls on top of the others. We use one while a
-- window is open, and a small one with only the "open" buttons while none is.
do
  local ui = Display.toolkit
  local function newLayer(name, first) return { name = name, first = first, items = {}, active = false } end
  local inside, open = newLayer("CommsUI", 199000), newLayer("CommsUIOpen", 199500)
  local held, raised, lastCheck, lastPress, keysInside = false, 0, 0, {}, {}
  local modifiers, modifiersAt

  local function readModifiers()
    if modifiers and now() - modifiersAt < 2 then return modifiers end
    local base = lfs.writedir() .. "Config\\Input\\"
    modifiers, modifiersAt = {}, now()
    for _, path in ipairs({ "Config\\Input\\Aircrafts\\modifiers.lua", base .. "modifiers.lua",
                            base .. "CommandMenu\\modifiers.lua", base .. "CommsUI\\modifiers.lua" }) do
      for name, modifier in pairs(Files.load(path) or {}) do modifiers[name] = modifier end
    end
    return modifiers
  end

  local function remove(layer)
    if not layer.active then return end
    layer.active = false
    safely("removing a control layer", ui.Input.removeLayerFromStack, layer.name)
    safely("deleting a control layer", ui.Input.deleteLayer, layer.name)
  end

  local function heldFor(layer, item, added)
    local list
    for _, name in pairs(item.modifiers or {}) do
      local modifier = readModifiers()[name] or (Keys.MODIFIER[name] and { key = name, device = ui.Input.getKeyboardDeviceName() })
      local event = modifier and Keys.event(modifier.key)
      if event == nil then Log.once("NOTE: unknown modifier " .. tostring(name)); return nil, false end
      local id = ui.Input.getDeviceId(modifier.device)
      if not added[name] then
        added[name] = true
        ui.Input.addReformer(layer.name, event, id, modifier.switch or false)
      end
      list = list or {}
      list[#list + 1] = { key = event, deviceId = id }
    end
    return list, true
  end

  local function add(layer)
    if layer.active or #layer.items == 0 or not ui.Input then return end
    layer.active = true
    local _, ok = safely("adding a control layer", function()
      if ui.Input.getLayerExists(layer.name) then ui.Input.deleteLayer(layer.name) end
      ui.Input.createLayer(layer.name)
      local added = {}
      for i, item in ipairs(layer.items) do
        local with, usable = heldFor(layer, item, added)
        if usable then ui.Input.addKeyCombo(layer.name, item.event, item.deviceId, with, layer.first + i, nil, -(layer.first + i)) end
      end
      ui.Input.setTopLayer(layer.name)
    end)
    if not ok then remove(layer) end
  end

  -- keys: heard by our window, so they only have to be kept from the aircraft. buttons: read through a layer.
  function Capture.use(keys, buttons, openButtons)
    remove(open)
    keysInside, inside.items, open.items = keys, buttons, openButtons
    lastCheck = 0
  end

  function Capture.take()
    raised = 0
    remove(open)
    add(inside)
    if held or not ui.Input then return end
    local result, ok = safely("taking the keys", function()
      local wanted, used = {}, {}
      for _, key in ipairs(keysInside) do
        if key.event ~= nil and not used[key.event] then used[key.event] = true; wanted[#wanted + 1] = key.event end
      end
      if #wanted == 0 then return false end
      Api.lockKeyboardInput(wanted)
      return true
    end)
    held = ok and result == true
  end

  function Capture.giveBack()
    remove(inside)
    lastCheck = 0                              -- listen for the "open" buttons again at once
    if not held then return end
    held = false
    safely("giving the keys back", Api.unlockKeyboardInput, true)
  end

  -- DCS put its own menu buttons on top, so go above them
  function Capture.raise() remove(inside); Capture.take() end

  function Capture.stop() Capture.giveBack(); remove(open) end

  -- DCS can put other controls on top a moment after our window opens. Ours must stay above them.
  function Capture.keepOnTop()
    if not inside.active or raised >= 20 or ui.Input.getLayerStack()[1] == inside.name then return end
    raised = raised + 1
    remove(inside)
    add(inside)
  end

  -- Keeps the "open" buttons above the aircraft's own controls, also after a change of aircraft
  function Capture.keepListening()
    if #open.items == 0 or not ui.Input or now() - lastCheck < 0.5 then return end
    lastCheck = now()
    local ours, aircraft
    for i, name in ipairs(ui.Input.getLayerStack()) do
      if name == open.name then ours = i end
      if not aircraft and tostring(name):find("^Unit ") then aircraft = i end
    end
    if ours and aircraft and ours < aircraft then return end
    remove(open)
    if aircraft then add(open) end
  end

  local function read(layer, fn)
    if not layer.active then return end
    for _, action in ipairs(ui.Input.getInputActions()) do
      local index = (tonumber(action.action) or 0) - layer.first
      local item = layer.items[index]
      if item and not action.hasValue then
        local t, id = now(), layer.first + index
        if t - (lastPress[id] or 0) > 0.08 then fn(item) end      -- DCS can report one press twice
        lastPress[id] = t
        if not layer.active then return end
      end
    end
  end
  function Capture.readInside(fn) read(inside, fn) end
  function Capture.readOpen(fn) read(open, fn); read(inside, fn) end   -- the first layer stays for a moment after closing
end
