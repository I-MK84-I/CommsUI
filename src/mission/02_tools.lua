-- Small things that several parts use.
do
  local seen = {}
  local function once(text) if not seen[text] then seen[text] = true; Tools.report(text) end end

  -- The time in the mission, for lines such as "Ended at 14:05"
  local function clock() local t = math.floor(timer.getAbsTime()) % 86400 return string.format("%02d:%02d", math.floor(t / 3600), math.floor(t % 3600 / 60)) end

  local function degreesOf(place)
    local lat, long = coord.LOtoLL({ x = place.x, y = 0, z = place.z })
    local function degrees(value, plus, minus, width)
      local whole = math.floor(math.abs(value) * 60000 + 0.5)
      return string.format("%s %0" .. width .. "d %06.3f", value < 0 and minus or plus, math.floor(whole / 60000), (whole % 60000) / 1000)
    end
    return degrees(lat, "N", "S", 2) .. "   " .. degrees(long, "E", "W", 3)
  end
  local function milesTo(place, player)
    local at = player.unit:getPoint()
    return string.format("%.0f nm", math.sqrt((place.x - at.x) ^ 2 + (place.z - at.z) ^ 2) / 1852)
  end

  -- Short lines, never cut inside a word or a letter
  local function wrap(long, lines, most)
    for part in long:gsub("%s*[\r\n]+%s*", "\n"):gmatch("[^\n]+") do
      local line = ""
      for word in part:gmatch("%S+") do
        if #line > 0 and #line + #word > 95 then
          if #lines >= most then return end
          lines[#lines + 1], line = line, ""
        end
        line = #line > 0 and line .. " " .. word or word
      end
      if #line > 0 and #lines < most then lines[#lines + 1] = line end
    end
  end

  local function sideOf(value)
    if value == nil or value == "blue" or value == coalition.side.BLUE then return coalition.side.BLUE end
    if value == "red" or value == coalition.side.RED then return coalition.side.RED end
  end

  local function listOf(value) return type(value) == "table" and value or value ~= nil and { value } or {} end

  -- What is wrong with a table of settings, or nil. "allowed" says what each one must be. A misspelled setting is reported, not ignored
  local function problemIn(settings, allowed)
    if type(settings) ~= "table" then return "it needs a table of settings, in curly brackets" end
    for key, value in pairs(settings) do
      local want = allowed[key]
      if not want then return "there is no setting called '" .. tostring(key) .. "'" end
      if want ~= "any" and type(value) ~= want then return "'" .. key .. "' must be a " .. want .. ", not a " .. type(value) end
    end
  end

  Tools.once, Tools.clock, Tools.coordinates, Tools.distance, Tools.wrap = once, clock, degreesOf, milesTo, wrap
  Tools.sideOf, Tools.listOf, Tools.problemIn = sideOf, listOf, problemIn
end
