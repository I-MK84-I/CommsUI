-- The radios of the aircraft, shown above the Radio window's menu. Choosing one asks the aircraft's
-- intercom to use it, which is also what DCS's own menu does. Frequencies are never changed.
do
  -- Device numbers as listed in each aircraft's own files. If they are wrong, for example after an update, the
  -- radios are searched for instead. A third value is the step a radio is tuned in, where it reports a value
  -- well beside its panel (ARC-186).
  --   knob:    where the cockpit's radio selector can be read: a number for each seat, the size of a step, and
  --            the radio at each position
  --   buttons: the intercom takes no orders, and each radio has a push button. "press" is the command, and
  --            "shows" the number that tells whether it is in
  --   again:   the radio is picked with a switch on every call, so the last choice can simply be used again
  local KNOWN = {
    ["FA-18C_hornet"] = { intercom = 40, again = true, { 38, "COMM 1" }, { 39, "COMM 2" } },
    ["CH-47Fbl1"]     = { intercom = 61, knob = { seats = { [0] = 613, [1] = 646 }, step = 0.05, [1] = 52, [2] = 50, [3] = 51, [4] = 53 },
                          { 50, "UHF" }, { 51, "VHF", 25000 }, { 52, "FM" }, { 53, "HF" } },
    ["AH-64D_BLK_II"] = { intercom = 67, { 58, "VHF", 25000 }, { 57, "UHF" }, { 59, "FM 1" }, { 60, "FM 2" }, { 61, "HF" } },
    ["UH-1H"]         = { intercom = 21, knob = { seats = { [0] = 30, [1] = 30 }, step = 0.1, [2] = 23, [3] = 22, [4] = 20 },
                          { 23, "FM" }, { 22, "UHF" }, { 20, "VHF" } },
    ["SA342"]         = { intercom = 4, buttons = { device = 35,
                            [0] = { [5] = { press = 3244, shows = 452 }, [27] = { press = 3245, shows = 453 }, [30] = { press = 3246, shows = 454 } },
                            [1] = { [5] = { press = 3274, shows = 455 }, [27] = { press = 3275, shows = 456 }, [30] = { press = 3276, shows = 457 } } },
                          { 5, "VHF" }, { 30, "UHF" }, { 27, "FM" } },
  }

  -- In the air many aircraft open DCS's menu only with their own radio switch. Which one, from their own files:
  -- the device, the command and its value. A number in brackets is a radio with another switch. "copilot" is the
  -- command in the second seat. "once" is a switch that is not let go.
  local SWITCH = {
    ["FA-18C_hornet"] = { device = 13, press = 3027, value = 0.2, [39] = { device = 13, press = 3028, value = 0.4 } },
    ["CH-47Fbl1"]     = { device = 61, press = 3001, value = 1 },
    ["AH-64D_BLK_II"] = { device = 25, press = 3017, value = -1 },
    ["UH-1H"]         = { device = 21, press = 3009, value = 1, copilot = 3010 },
    ["JF-17"]         = { device = 24, press = 10073, value = 1, once = true, [26] = { device = 24, press = 10074, value = 1, once = true } },
    ["TF-51D"]        = { on = "iCommandPlane_P_51_PTT_on", off = "iCommandPlane_P_51_PTT_off" },
  }

  local radios, intercom, setup, aircraft = {}, nil, {}, "?"
  local captions, lastChoice = {}, {}            -- what DCS calls each radio, and the last choice in each aircraft
  local current, focus                           -- the radio in use, and the one reached with the keys
  local cockpit, original, settling              -- the selector's radio, the one to put back, and when to look again
  local trying, pressed, back, readAt = nil, nil, nil, 0
  local M                                        -- the open Radio window: display, message(text), ready() and heading()

  ---- Asking the aircraft's devices. They belong to the aircraft, so every question may fail.
  -- Asking a device of an aircraft that is gone crashes DCS, and nothing can catch that. So only the numbers of
  -- devices are kept, and each device is fetched again in the frame in which it is asked.
  local function can(device, name)
    local ok, method = pcall(function() return device[name] end)
    return ok and type(method) == "function"
  end
  local function ask(device, name, ...)
    local ok, result = pcall(device[name], device, ...)
    if ok then return result end
    Log.once("NOTE: asking a radio device for '" .. name .. "' failed: " .. tostring(result))
  end
  local function deviceOf(id)
    local ok, device = pcall(function() return Export.GetDevice(id) end)
    return ok and (type(device) == "table" or type(device) == "userdata") and device or nil
  end
  local function isRadio(device)
    return device and can(device, "get_frequency") and can(device, "is_on") and can(device, "get_modulation")
  end
  local function ownAircraft()
    local ok, own = pcall(function() return Export.LoGetSelfData() end)
    return ok and type(own) == "table" and tostring(own.Name) or "?"
  end
  local function seat()
    local ok, number = pcall(function() return Export.LoGetPlayerSeat() end)
    return ok and tonumber(number) or 0
  end
  local function nameOf(id)
    for _, radio in ipairs(radios) do if radio.id == id then return radio.name end end
    return id == false and "no radio" or "unknown"
  end

  -- The radio set in the cockpit: its device number, false for a position without a radio (such as
  -- intercom), or nil when this aircraft's selector cannot be read
  local function readCockpit()
    local panel = (setup.knob or setup.buttons) and deviceOf(0)
    if not panel or not can(panel, "get_argument_value") then return nil end
    if setup.buttons then
      local mine = setup.buttons[seat()]
      if not mine then return nil end
      for id, button in pairs(mine) do
        if (tonumber(ask(panel, "get_argument_value", button.shows)) or 0) > 0.5 then return id end
      end
      return false
    end
    local number = setup.knob.seats[seat()]
    local value = number and tonumber(ask(panel, "get_argument_value", number))
    if not value then return nil end
    return setup.knob[math.floor(value / setup.knob.step + 0.5)] or false
  end

  local function release()
    local held = pressed
    pressed = nil
    if held and held.off then safely("letting go of the radio switch", Export.LoSetCommand, held.off)
    elseif held then
      local device = deviceOf(held.device)
      if device and can(device, "performClickableAction") then ask(device, "performClickableAction", held.press, 0) end
    end
  end

  -- Makes the aircraft use a radio. Returns false if that is not possible.
  local function use(id)
    if setup.buttons then
      local mine, device = setup.buttons[seat()], deviceOf(setup.buttons.device)
      local button = mine and mine[id]
      if not button or not device or not can(device, "performClickableAction") then return false end
      if readCockpit() == id then return true end          -- already in: do not press it again
      release()
      ask(device, "performClickableAction", button.press, 1)
      pressed = { device = setup.buttons.device, press = button.press, at = now() + 0.15 }
      return true
    end
    local device = intercom and deviceOf(intercom)
    if not device or not can(device, "set_communicator") then return false end
    if can(device, "make_setup_for_communicator") then ask(device, "make_setup_for_communicator", id) end
    ask(device, "set_communicator", id)
    return true
  end

  -- Presses the aircraft's own radio switch for a moment. Returns false when we do not know it
  function Radios.pressSwitch()
    local name = ownAircraft()
    local one = SWITCH[name]
    if not one then return false end
    one = one[lastChoice[name]] or one
    release()
    if one.on then
      local actions = Display.toolkit.Input and Display.toolkit.Input.getEnvTable().Actions or {}
      if not actions[one.on] or not actions[one.off] then return false end
      local _, ok = safely("pressing the radio switch", Export.LoSetCommand, actions[one.on])
      pressed = { off = actions[one.off], at = now() + 0.15 }
      return ok
    end
    local device = deviceOf(one.device)
    if not device or not can(device, "performClickableAction") then return false end
    local press = seat() == 1 and one.copilot or one.press
    ask(device, "performClickableAction", press, one.value)
    if not one.once then pressed = { device = one.device, press = press, at = now() + 0.15 } end
    return true
  end

  ---- Finding the radios
  local function search()
    radios, intercom, setup = {}, nil, {}
    for id = 1, 120 do
      local device = deviceOf(id)
      if device and not intercom and can(device, "set_communicator") then intercom = id
      elseif isRadio(device) and #radios < 6 then radios[#radios + 1] = { id = id, name = "Radio " .. (#radios + 1) } end
    end
  end

  -- Returns how many there are
  function Radios.find()
    if back then Radios.putBack() end
    aircraft, radios, intercom, setup = ownAircraft(), {}, nil, {}
    current, focus, cockpit, original, settling, trying, M = nil, nil, nil, nil, nil, nil, nil
    if aircraft == "?" then Log.once("The player's aircraft could not be read"); return 0 end
    local known = KNOWN[aircraft] or aircraft:find("^SA342") and KNOWN.SA342
    if known then
      setup = known
      local device = deviceOf(known.intercom)
      if device and can(device, "set_communicator") then intercom = known.intercom end
      for _, one in ipairs(known) do
        local radio = deviceOf(one[1])
        if isRadio(radio) then radios[#radios + 1] = { id = one[1], name = one[2], step = one[3] } end
      end
    end
    if not known or not intercom or #radios < #known then search() end
    local names = {}
    for i, radio in ipairs(radios) do names[i] = radio.id .. "=" .. radio.name end
    Log.once("Radios in " .. aircraft .. (setup == known and "" or " (searched)") .. ": " .. table.concat(names, ", ") .. "; intercom " .. (intercom and "found" or "NOT found"))
    return #radios
  end

  ---- Showing them
  function Radios.draw()
    for i, radio in ipairs(radios) do
      local device = deviceOf(radio.id)
      if not isRadio(device) then device = nil end
      local on, frequency, kind
      if device then on, frequency, kind = ask(device, "is_on"), ask(device, "get_frequency"), ask(device, "get_modulation") end
      local value = "OFF"
      radio.on = on == true or tonumber(on) == 1
      if radio.on and type(frequency) == "number" and frequency > 0 then
        -- DCS makes radios slightly inaccurate on purpose. From 30 MHz up they are tuned in steps of 5 kHz or more
        local step = radio.step or frequency >= 29.9e6 and 5000 or 1000
        value = string.format("%.3f", math.floor(frequency / step + 0.5) * step / 1e6) .. (kind == 0 and " AM" or kind == 1 and " FM" or "")
      elseif radio.on then value = "---" end
      M.display:setTile(i, radio.name, value, radio.id == current, focus == i, radio.on)
    end
  end

  ---- Choosing one
  function Radios.choose(index, silent)
    local radio = radios[index]
    if not radio or not M.ready() then return end
    focus = nil
    local function no(text) Radios.draw(); M.message(text) end
    if not radio.on then return no(radio.name .. " is switched off.") end
    if not intercom and not setup.buttons then return no("The radio cannot be changed from here in this aircraft.") end
    local before = M.heading()
    if not use(radio.id) then return no("The radio cannot be changed from this seat.") end
    if original == nil then original = cockpit end
    settling = (setup.knob or setup.buttons) and now() + 0.6 or nil
    trying = { radio = radio, at = now(), before = before }
    current, lastChoice[aircraft] = radio.id, radio.id
    Log.write("Radio chosen: " .. radio.name .. (silent and " (again)" or ""))
    Radios.draw()
    M.message("Using " .. radio.name .. (original and original ~= radio.id and " until this window closes." or "."))
  end

  -- Did DCS follow? The name above its menu changes.
  local function check()
    if not trying or now() - trying.at < 0.5 then return end
    local try, seen = trying, nil
    trying = nil
    for text in pairs(M.heading()) do if text == captions[try.radio.id] or not try.before[text] then seen = text end end
    if seen then captions[try.radio.id] = seen end
    Log.once("DCS " .. (seen and "shows '" .. seen .. "'" or "shows no change") .. " after choosing " .. try.radio.name)
  end

  -- Follows the cockpit's selector while the window is open, also when the player turns it
  local function follow()
    if settling and now() < settling then return end
    local set = readCockpit()
    if settling then
      settling = nil
      if setup.buttons and set ~= current then
        Log.write("NOTE: wanted " .. nameOf(current) .. ", but the cockpit shows " .. nameOf(set))
        M.message("The aircraft did not change the radio.")
        current, original = set or nil, nil
      end
    elseif set ~= cockpit then
      Log.write("Radio selector turned in the cockpit: " .. nameOf(set))
      current, original = set or nil, nil
    end
    cockpit = set
  end

  -- The window shows its first page
  -- adopted: the player opened DCS's menu with the switch of this radio
  function Radios.start(window, adopted)
    M = window
    local words = M.heading()
    for _, radio in ipairs(radios) do if captions[radio.id] and words[captions[radio.id]] then current = radio.id end end
    if adopted then
      -- DCS's name for a radio starts with the one on the panel, for example "COMM1: ARC-210"
      local function plain(text) return (text:lower():gsub("[%s%-]", "")) end
      for _, radio in ipairs(radios) do
        for text in pairs(words) do if not current and plain(text):find(plain(radio.name) .. ":", 1, true) == 1 then current = radio.id end end
      end
      if current then lastChoice[aircraft] = current end
    end
    cockpit = readCockpit()
    if words.AUTO then M.message("Easy communication is on: DCS chooses the radio by itself.")
    elseif #radios == 0 then M.message("No radios can be read in this aircraft or on this server.")
    elseif cockpit then current = cockpit
    elseif not current then
      Radios.draw()
      if setup.again and not adopted then         -- otherwise it would change the radio that the player just pressed
        for i, radio in ipairs(radios) do if radio.id == lastChoice[aircraft] and radio.on then Radios.choose(i, true) end end
      end
      if not current then M.message(adopted and "To use another radio, choose it at the top." or "Choose a radio at the top.") end
    end
    Radios.draw()
  end

  function Radios.windowFrame()
    if not M then return end
    if #radios > 0 and now() - readAt > 0.25 then
      readAt = now()
      if (setup.knob or setup.buttons) and M.ready() then follow() end
      Radios.draw()
    end
    check()
  end

  -- Previous on the first item goes up to the radios. Returns true when the key was used here.
  function Radios.key(means, onFirst)
    if not M then return false end
    if not focus then
      if means ~= "previous" or #radios == 0 or not onFirst then return false end
      focus = 1
      for i, radio in ipairs(radios) do if radio.id == current then focus = i end end
    elseif means == "next" or means == "previous" then focus = (focus - 1 + (means == "next" and 1 or -1)) % #radios + 1
    elseif means == "select" then Radios.choose(focus); return true
    else
      focus = nil
      Radios.draw()
      return means == "return"
    end
    Radios.draw()
    return true
  end

  ---- Afterwards: put back the radio that was set in the cockpit. A call needs a moment to go out first.
  function Radios.closed(called)
    if original then back = { id = original, name = nameOf(original), aircraft = aircraft, cockpit = readCockpit(), at = now() + (called and 4 or 0.3) } end
    original, settling, trying, M = nil, nil, nil, nil
  end

  function Radios.putBack()
    local one = back
    back = nil
    if ownAircraft() ~= one.aircraft then return Log.write("Radio not put back: the aircraft changed") end
    if readCockpit() ~= one.cockpit then return Log.write("Radio not put back: the selector was turned in the meantime") end
    use(one.id)
    Log.write("Radio put back to the cockpit's setting: " .. one.name)
  end

  function Radios.frame()
    if pressed and now() >= pressed.at then release() end
    if back and now() >= back.at then safely("putting the radio back", Radios.putBack) end
  end

  function Radios.aircraft() return ownAircraft() end
  -- In an aircraft with a switch for each radio: do we know which one the player pressed?
  function Radios.knowsSwitch()
    for id in pairs(SWITCH[ownAircraft()] or {}) do if type(id) == "number" then return current ~= nil end end
    return true
  end
  function Radios.forget() original, back, pressed, trying, M = nil, nil, nil, nil, nil end
end
