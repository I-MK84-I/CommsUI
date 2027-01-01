-- Reads the player's keys from DCS's Controls screen. Nothing is ever changed there.
--   Section "CommsUI"      : keys that open a window
--   Section "Command menu" : DCS's radio menu keys, used inside our windows
do
  local ui = Display.toolkit
  local INSIDE = { ICommandMenuItemPrev = "previous", ICommandMenuItemNext = "next", ICommandMenuSelectCurrentItem = "select", ICommandMenuReturn = "return" }
  local INSIDE_NAMES = { ["command menu previous item"] = "previous", ["command menu next item"] = "next",
    ["command menu select item"] = "select", ["command menu return"] = "return" }
  -- Chosen after reading the keys of about 40 aircraft: see "Standard keys" in project.md. All can be pressed with the left hand.
  -- The numbers and standard keys must match the files in Mods\Services\CommsUI\Input
  Keys.OPEN = {
    { means = "open tasking", window = "tasking", number = 199701, key = "V", alt = true },
    { means = "open f10",     window = "f10",     number = 199702, key = "F", alt = true },
    { means = "open cargo",   window = "cargo",   number = 199703, key = "C", alt = true },
    { means = "open radio",   window = "radio",   number = 199704, key = "R", alt = true },
    { means = "open list",    window = "list",    number = 199705, key = "X" },
    { means = "open crew",    window = "crew",    number = 199706, key = "G", alt = true },
    { means = "unload everything", window = "unload", number = 199707 },            -- no window and no standard key: it acts at once
  }
  Keys.windowFor = {}
  for _, one in ipairs(Keys.OPEN) do Keys.windowFor[one.means] = one.window end

  -- DCS's Controls screen and its windows use different names for some keys
  local WINDOW_NAME = { Enter = "return", NumEnter = "enter", Esc = "escape", Back = "backspace", PageUp = "page up",
    PageDown = "page down", ["Num+"] = "[\\+]", ["Num-"] = "[-]", ["Num*"] = "[*]", ["Num/"] = "[/]", ["Num."] = "[.]" }
  Keys.MODIFIER = { LShift = "shift", RShift = "shift", LCtrl = "ctrl", RCtrl = "ctrl", LAlt = "alt", RAlt = "alt" }

  local function hotKeyFor(combo)
    if combo.key:find("^Num") then return nil end         -- windows do not hear the number pad
    local name, held = WINDOW_NAME[combo.key] or combo.key:lower(), {}
    if name:find(" ") then return nil end                 -- nor names with a space
    for _, modifier in pairs(combo.reformers or {}) do
      if not Keys.MODIFIER[modifier] then return nil end
      held[Keys.MODIFIER[modifier]] = true
    end
    for _, modifier in ipairs({ "alt", "shift", "ctrl" }) do
      if held[modifier] then name = modifier .. "+" .. name end
    end
    return name
  end

  local function comboName(combo)
    local parts = {}
    for _, modifier in pairs(combo.reformers or {}) do parts[#parts + 1] = modifier end
    table.sort(parts)
    parts[#parts + 1] = tostring(combo.key)
    return table.concat(parts, "+")
  end

  function Keys.event(name)
    local utils = package.loaded["Input.Utils"]
    local event = utils and utils.getInputEvent(name)
    if event == nil and ui.Input then event = ui.Input.getEnvTable().Events["KEY_" .. name:upper()] end
    return event
  end

  -- What does this saved entry do? DCS saves the action's number at the start of the entry's name.
  local meanings
  local function meaningOf(hash, entry)
    if not meanings then
      meanings = {}
      for _, one in ipairs(Keys.OPEN) do meanings[tostring(one.number)] = one.means end
      local actions = ui.Input and ui.Input.getEnvTable().Actions or {}
      for i = 1, 12 do
        local number = actions["ICommandMenuItem" .. i]
        if number ~= nil then meanings[tostring(number)] = i end
      end
      for action, means in pairs(INSIDE) do
        if actions[action] ~= nil then meanings[tostring(actions[action])] = means end
      end
    end
    local name = tostring(entry.name):lower()
    return meanings[tostring(hash):match("^d(%-?%d+)")] or tonumber(name:match("^command menu item (%d+)$")) or INSIDE_NAMES[name]
  end

  -- Applies a player's saved changes to the standard keys
  local function withChanges(standard, changes)
    local touched, result = {}, {}
    for _, entry in pairs(changes or {}) do
      for _, group in ipairs({ "added", "removed", "changed" }) do
        for _, combo in pairs(entry[group] or {}) do touched[comboName(combo)] = true end
      end
    end
    for _, one in ipairs(standard) do
      if not touched[comboName(one.combo)] then result[#result + 1] = one end
    end
    for hash, entry in pairs(changes or {}) do
      local means = meaningOf(hash, entry)
      for _, group in ipairs({ "added", "changed" }) do
        for _, combo in pairs(entry[group] or {}) do
          if means and combo.key then result[#result + 1] = { means = means, combo = combo } end
        end
      end
    end
    return result
  end

  -- Fills two lists: keys that a window can hear, and buttons that need a control layer (part 6)
  local function readSection(section, standard, keys, buttons)
    local folder = lfs.writedir() .. "Config\\Input\\" .. section .. "\\"
    local function addButton(one, event, device)
      buttons[#buttons + 1] = { means = one.means, label = comboName(one.combo), event = event,
        deviceId = ui.Input.getDeviceId(device), modifiers = one.combo.reformers }
    end
    local saved = Files.load(folder .. "keyboard\\Keyboard.diff.lua")
    for _, one in ipairs(withChanges(standard, saved and saved.keyDiffs)) do
      local hotKey, event = hotKeyFor(one.combo), Keys.event(one.combo.key)
      if hotKey then keys[#keys + 1] = { means = one.means, hotKey = hotKey, label = comboName(one.combo), event = event }
      elseif event ~= nil and ui.Input then addButton(one, event, ui.Input.getKeyboardDeviceName())
      else Log.once("NOTE: cannot use the key " .. comboName(one.combo)) end
    end
    if not ui.Input then return end
    safely("reading HOTAS buttons", function()
      for _, device in ipairs(ui.Input.getDevices()) do
        if device ~= ui.Input.getKeyboardDeviceName() then
          for _, kind in ipairs({ "joystick", "mouse" }) do
            local changes = Files.load(folder .. kind .. "\\" .. device .. ".diff.lua")
            for _, one in ipairs(withChanges({}, changes and changes.keyDiffs)) do
              local event = Keys.event(one.combo.key)
              if event ~= nil then addButton(one, event, device) end
            end
          end
        end
      end
    end)
  end

  function Keys.read()
    local keys, buttons, inside, open = {}, {}, {}, {}
    for i = 1, 12 do inside[i] = { means = i, combo = { key = "F" .. i } } end
    for _, one in ipairs(Keys.OPEN) do if one.key then open[#open + 1] = { means = one.means, combo = { key = one.key, reformers = { "LCtrl", "LShift", one.alt and "LAlt" or nil } } } end end
    readSection("CommandMenu", inside, keys, buttons)
    readSection("CommsUI", open, keys, buttons)
    local function order(a, b) return tostring(a.means) .. a.label < tostring(b.means) .. b.label end
    table.sort(keys, order)
    table.sort(buttons, order)
    return keys, buttons
  end

  -- A text that changes whenever the player changes any of these keys
  function Keys.fingerprint()
    local text = {}
    for _, section in ipairs({ "CommandMenu", "CommsUI" }) do
      for _, kind in ipairs({ "keyboard", "joystick", "mouse" }) do
        local folder = lfs.writedir() .. "Config\\Input\\" .. section .. "\\" .. kind
        if lfs.attributes(folder, "mode") == "directory" then
          for name in lfs.dir(folder) do
            if name:find("%.lua$") then text[#text + 1] = section .. kind .. name .. tostring(lfs.attributes(folder .. "\\" .. name, "modification")) end
          end
        end
      end
    end
    table.sort(text)
    return table.concat(text, " ")
  end
end
