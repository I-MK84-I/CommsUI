-- The radial menu: another look for the Radio, Ground Crew, F10, CTLD and Cargo windows. The window's own key opens it. The
-- player looks towards an item, and the same key chooses it. It is drawn with ready-made pictures, and answers to the same calls as a window of part 4.
Wheel.__index = Wheel

do
  local ui, px, COLOUR = Display.toolkit, Look.px, Look.COLOUR
  local PICTURES = lfs.writedir() .. "Mods\\Services\\CommsUI\\Wheel\\"
  local SIZES = { { 540, 12, "small" }, { 640, 14, "medium" }, { 760, 16, "large" } }      -- width, lettering, name
  local HUB, RIM, LABEL = 108 / 640, 300 / 640, 208 / 640      -- parts of the width, as in the pictures
  local BEYOND, MOST = 12, 8                   -- degrees from the dead zone to the rim, and slices on one wheel
  local SIDEWAYS = 0.02                        -- part of the width for each degree, in the row of radios
  local TILE, GAP, LINE = 24, 8, 22
  local dead, lastStyle = 8, {}

  ---- The player's choices in DCS's Options, Special
  -- DCS saves them at once in Config\options.lua, but tells mods the old ones until it restarts. So the file is
  -- read, and only when it has changed. It is never written.
  local OPTIONS = lfs.writedir() .. "Config\\options.lua"
  local readAt, saved
  local function options(id)
    local changedAt = lfs.attributes(OPTIONS, "modification")
    if changedAt ~= nil and changedAt ~= readAt then
      local chunk, found = loadfile(OPTIONS), {}
      if chunk then
        setfenv(chunk, found)                  -- it holds only values, so it gets no functions to use
        local ok = pcall(chunk)
        if ok and type(found.options) == "table" then
          readAt, saved = changedAt, asTable(asTable(found.options.plugins).CommsUI)
        end
      end
    end
    local mine = saved or asTable(asTable(asTable(safely("reading the options", Api.getUserOptions)).plugins).CommsUI)
    local size = tonumber(mine.wheelSize)
    return tonumber(mine[id .. "Style"]) == 1, math.max(4, math.min(20, tonumber(mine.deadZone) or 8)), SIZES[size] and size or 2
  end

  -- Read each time such a window opens: id is "radio", "crew", "f10", "ctld" or "cargo", and each has its own choice. Returns the size to use, or nothing when the player uses the list
  function Wheel.use(id)
    local wanted, zone, size = options(id)
    if wanted and not lfs.attributes(PICTURES .. "wheel8.png", "mode") then
      Log.once("PROBLEM: the wheel's pictures are missing, so the list is used. Copy the folder 'Mods' again, see README.txt")
      wanted = false
    end
    dead = zone
    local style = wanted and "wheel, " .. SIZES[size][3] .. ", dead zone " .. zone .. " degrees" or "list"
    if style ~= lastStyle[id] then lastStyle[id] = style; Log.write("Style of '" .. id .. "': " .. style) end
    return wanted and size or nil
  end

  ---- Where the player looks, seen from the aircraft: degrees to the right and up
  local votes = 0
  local function dot(a, b) return a.x * b.x + a.y * b.y + a.z * b.z end

  -- The aircraft's own directions in the world: forward, up and right
  local function directions(own, sign)
    local ch, sh, cp, sp = math.cos(own.Heading), math.sin(own.Heading), math.cos(own.Pitch), math.sin(own.Pitch)
    local cb, sb = math.cos(own.Bank * sign), math.sin(own.Bank * sign)
    local up, right = { x = -sp * ch, y = cp, z = -sp * sh }, { x = -sh, y = 0, z = ch }
    return { x = cp * ch, y = sp, z = cp * sh },
      { x = up.x * cb + right.x * sb, y = up.y * cb + right.y * sb, z = up.z * cb + right.z * sb },
      { x = right.x * cb - up.x * sb, y = right.y * cb - up.y * sb, z = right.z * cb - up.z * sb }
  end

  local function look()
    local ok, camera = pcall(function() return Export.LoGetCameraPosition() end)
    if not ok or type(camera) ~= "table" or type(camera.x) ~= "table" then
      Log.once("PROBLEM: DCS does not tell where the player looks: " .. tostring(camera))
      return nil
    end
    local found, own = pcall(function() return Export.LoGetSelfData() end)
    local forward, up, right = { x = 1, y = 0, z = 0 }, { x = 0, y = 1, z = 0 }, { x = 0, y = 0, z = 1 }
    if found and type(own) == "table" and tonumber(own.Heading) and tonumber(own.Pitch) and tonumber(own.Bank) then
      -- Is a bank to the right a positive number? The view leans with the aircraft, so it tells us
      if math.abs(own.Bank) > 0.35 and math.abs(own.Bank) < 1.4 and type(camera.z) == "table" then
        votes = math.max(-30, math.min(30, votes + (camera.z.y * math.sin(own.Bank) < 0 and 1 or -1)))
      end
      forward, up, right = directions(own, votes < 0 and -1 or 1)
    else Log.once("NOTE: this server does not give the aircraft's own movement, so turning moves the wheel's dot") end
    return math.deg(math.atan2(dot(camera.x, right), dot(camera.x, forward))),
      math.deg(math.asin(math.max(-1, math.min(1, dot(camera.x, up))))), found and type(own) == "table"
  end

  ---- Drawing
  local function writing(colour, size, bold) return Look.flat("Static", COLOUR.clear, COLOUR[colour], bold ~= false, size, "middle") end
  local pictures = {}
  local function picture(name, size)
    local key = name .. size
    if not pictures[key] then
      local state = { picture = { file = PICTURES .. name .. ".png", color = "0xffffffff", size = { horz = size, vert = size },
        horzAlign = { type = "min" }, vertAlign = { type = "min" } } }
      pictures[key] = { version = 1, skinData = { type = "Static", params = {}, states = { released = { state, state }, disabled = { state } } } }
    end
    return pictures[key]
  end

  local function change(cell, text, skin)
    if cell.text ~= text then cell.text = text; cell.widget:setText(text) end
    if skin and cell.skin ~= skin then cell.skin = skin; cell.widget:setSkin(skin) end
  end

  -- Breaks a text into lines at its spaces. What does not fit on the last line is cut off by "..."
  local function length(text) return #text:gsub("[\128-\191]", "") end
  local function inLines(text, width, most)
    local lines = {}
    -- "(8 men)" at the end stays together
    text = tostring(text):gsub("%s(%b())$", function(last) return " " .. last:gsub("%s", "\1") end)
    for word in text:gmatch("%S+") do
      local last = lines[#lines]
      if last and length(last) + 1 + length(word) <= width then lines[#lines] = last .. " " .. word
      elseif #lines < most then lines[#lines + 1] = word
      else
        if last:sub(-3) ~= "..." then lines[#lines] = last .. "..." end
        break
      end
    end
    for i, line in ipairs(lines) do lines[i] = line:gsub("\1", " ") end
    return lines
  end

  function Wheel.new(title, tileCount, sizeNumber, onEvent)
    local screenW, screenH = ui.gui.GetWindowSize()
    Look.fitTo(screenH)
    local size = SIZES[sizeNumber]
    local w = setmetatable({ onEvent = onEvent, title = title, note = "", letters = size[2], names = {}, tiles = {}, hub = {}, labels = {}, items = {}, wheel = true,
      page = 1, changedAt = 0, entries = {}, placed = true }, Wheel)
    w.size = math.min(px(size[1]), screenH - px(2 * TILE + 2 * GAP + 2 * LINE) - 4)
    local above = tileCount > 0 and px(2 * TILE + GAP) or 0
    local height = above + w.size + px(GAP + 2 * LINE)
    -- The middle of the wheel is the middle of the screen, if the screen is high enough
    local top = math.max(0, math.min(screenH - height, math.floor((screenH - w.size) / 2) - above))
    w.width, w.height, w.top = w.size, height, above
    w.window = ui.Window.new(math.floor((screenW - w.size) / 2), top, w.size, height, "")
    local skin = ui.Skin.windowSkinTransparent()
    skin.skinData.params.headerHeight = 0
    w.window:setSkin(skin)
    w.window:setVisible(false)
    w.window:setHasCursor(false)               -- the mouse stays with the cockpit

    local function put(x, y, wide, high, look)
      local widget = ui.Static.new("")
      widget:setBounds(math.floor(x), math.floor(y), math.floor(wide), math.floor(high))
      widget:setSkin(look)
      w.window:insertWidget(widget)
      return { widget = widget, text = "", skin = look }
    end
    local middle = w.size / 2
    w.middle, w.lineHeight = middle, px(size[2] + 5)
    w.back = put(0, above, w.size, w.size, picture("wheel8", w.size))
    w.lit = put(0, above, w.size, w.size, picture("slice8-1", w.size))
    w.lit.widget:setVisible(false)
    for slot = 1, MOST do
      w.names[slot] = {}
      for line = 1, 3 do w.names[slot][line] = put(0, above, 10, w.lineHeight, writing("text", size[2])) end
    end
    local wide = w.size * HUB * 1.7
    for line = 1, 4 do
      w.hub[line] = put(middle - wide / 2, above + middle + (line - 3.0) * w.lineHeight * 1.1 + (line == 4 and px(6) or 0), wide, w.lineHeight * 1.1,
        line == 4 and writing("muted", size[2] - 2, false) or writing("accent", size[2] + 1))
    end
    if tileCount > 0 then
      local tileWidth = math.floor((w.size - px(GAP) * (tileCount - 1)) / tileCount)
      for i = 1, tileCount do
        local x, look = (i - 1) * (tileWidth + px(GAP)), Look.flat("Static", COLOUR.rowAlt, COLOUR.text, true, 13, "middle")
        w.tiles[i] = { put(x, 0, tileWidth, px(TILE), look), put(x, px(TILE), tileWidth, px(TILE), look), name = "", value = "", on = false }
      end
    end
    w.message = put(0, above + w.size + px(GAP), w.size, px(LINE), writing("accent", 13, false))
    w.message.widget:setVisible(false)
    w.message2 = put(0, above + w.size + px(GAP + LINE), w.size, px(LINE), writing("accent", 13, false))
    w.message2.widget:setVisible(false)
    w.dotSize = px(16)
    w.dot = put(0, above, w.dotSize, w.dotSize, picture("dot", w.dotSize))
    w.dot.widget:setVisible(false)
    return w
  end

  ---- The same calls as an ordinary window
  function Wheel:setVisible(visible)
    Display.showThrough(self.window, visible)
    self.keyed, self.page, self.slot = nil, 1, nil
    if not visible then return end
    -- The middle of the wheel is where the player looks now, and stays there until it closes
    self.x, self.y = 0, 0
    self.right, self.up = look()
    self.dot.widget:setVisible(self.right ~= nil)
  end

  function Wheel:setItems(_, items)
    local text = {}
    for i, item in ipairs(items) do text[i] = tostring(item.number) .. tostring(item[1]) end
    text = table.concat(text, "|")
    if text ~= self.signature then self.signature, self.keyed, self.changedAt = text, nil, now() end
    -- "place" says which page this is, for a window whose names can change while it stays on the same page
    local place = self.place or text
    if place ~= self.shownPlace then self.shownPlace, self.page = place, 1 end
    self.items = items
    self:draw()
  end
  function Wheel:setButton() end
  function Wheel:setLines(id, lines)
    self.note = lines[1] or ""
    self:showNote()
  end
  -- Below the wheel: what is lit, for example why it cannot be chosen, or else the window's own message
  function Wheel:showNote()
    local entry = self:entry(self:current())
    local lines = inLines(entry and entry.tip and not self.important and entry.tip or self.note or "", math.floor(self.size / px(7)), 2)
    for i, cell in ipairs({ self.message, self.message2 }) do
      change(cell, lines[i] or "", Look.flat("Static", COLOUR.header, entry and entry.off and not self.important and COLOUR.warning or COLOUR.accent, false, 13, "middle"))
      cell.widget:setVisible(lines[i] ~= nil)
    end
  end
  -- A radio above the wheel. It is marked while the player looks at it
  function Wheel:drawTile(i)
    local tile, lit = self.tiles[i], self:current() == -i
    local back = lit and COLOUR.buttonOver or tile.chosen and COLOUR.rowChosen or COLOUR.rowAlt
    change(tile[1], lit and ">  " .. tile.name .. "  <" or tile.name, Look.flat("Static", back, lit and COLOUR.accent or COLOUR.text, true, 13, "middle"))
    change(tile[2], tile.value, Look.flat("Static", back, tile.on and COLOUR.text or COLOUR.muted, false, 13, "middle"))
  end
  function Wheel:setTile(i, name, value, chosen, _, on)
    local tile = self.tiles[i]
    tile.name, tile.value, tile.chosen, tile.on = name, value, chosen, on
    self:drawTile(i)
  end

  ---- What is on the wheel: at most eight slices. "More" leads to the rest
  local function perPage(count) return count <= MOST and count or MOST - 1 end

  function Wheel:list()
    local all = {}
    for i, item in ipairs(self.items) do all[i] = { name = item[1], index = i, opens = item.opens, off = item.off, tip = item.tip, verb = item.verb } end
    return all
  end

  function Wheel:prepare()
    local all = self:list()
    local step = perPage(#all)
    self.page = math.max(1, math.min(self.page, #all <= MOST and 1 or math.ceil((#all - MOST) / step) + 1))
    local start = (self.page - 1) * step
    self.entries = {}
    local rest = #all - start
    for i = 1, rest <= MOST and rest or step do self.entries[i] = all[start + i] end
    if rest > MOST then self.entries[MOST] = { name = "More...", more = true, opens = true } end
  end

  function Wheel:draw()
    self:prepare()
    local count = #self.entries
    local wheel = picture("wheel" .. math.max(1, count), self.size)
    if self.back.skin ~= wheel then self.back.skin = wheel; self.back.widget:setSkin(wheel) end
    local wide = math.min(self.size * 0.3, 2 * self.size * LABEL * math.sin(math.pi / math.max(3, count)) * 0.98)
    if self.count ~= count then
      self.count = count
      for slot = 1, count do
        local angle = 2 * math.pi * (slot - 1) / count
        local x, y = self.middle + self.size * LABEL * math.sin(angle), self.top + self.middle - self.size * LABEL * math.cos(angle)
        self.names[slot].x, self.names[slot].y, self.names[slot].lines = x, y, nil
      end
    end
    for slot, name in ipairs(self.names) do
      local entry = self.entries[slot]
      local lines = entry and inLines(entry.name, math.floor(wide / px(self.letters * 0.56)), 3) or {}
      if entry and name.lines ~= #lines then
        name.lines = #lines
        for i = 1, 3 do
          name[i].widget:setBounds(math.floor(name.x - wide / 2), math.floor(name.y + (i - 1 - #lines / 2) * self.lineHeight), math.floor(wide), self.lineHeight)
        end
      end
      name.colour = entry and entry.off and "muted" or "text"
      for i = 1, 3 do change(name[i], lines[i] or "", writing(name.colour, self.letters)) end
    end
    self.lighted = false                       -- draw the lit slice again as well
    self:light()
  end

  -- What is lit: reached with Next and Previous, or looked at. A slice is 1 or more, a radio -1 or less
  function Wheel:current()
    local slot = self.ready and (self.keyed or self.slot) or nil
    return slot and self:entry(slot) and slot or nil
  end

  function Wheel:entry(slot)
    if not slot or slot > 0 then return self.entries[slot or 0] end
    local tile = self.tiles[-slot]
    return tile and { name = tile.name .. " " .. tile.value, tile = -slot }
  end

  function Wheel:light()
    local lit = self:current()
    local entry = self:entry(lit)
    if self.lighted ~= lit then
      for i, name in ipairs(self.names) do
        if i == self.lighted or i == lit then for line = 1, 3 do change(name[line], name[line].text, writing(i == lit and "accent" or name.colour, self.letters)) end end
      end
      self.lighted = lit
      if lit and lit > 0 then
        local slice = picture("slice" .. #self.entries .. "-" .. lit, self.size)
        self.lit.skin = slice
        self.lit.widget:setSkin(slice)
      end
      self.lit.widget:setVisible(lit ~= nil and lit > 0)
      for i = 1, #self.tiles do self:drawTile(i) end
    end
    local lines = inLines(entry and entry.name or self.title, math.floor(self.size * HUB * 1.7 / px((self.letters + 1) * 0.56)), 3)
    local offset = 3 - #lines
    for i = 1, 3 do change(self.hub[i], lines[i - offset] or "", writing(entry and "accent" or "text", self.letters + 1)) end
    local inside = self.page > 1 or not self.first
    change(self.hub[4], not self.ready and "" or entry and (entry.off and "Not possible now" or entry.opens and "Press to open" or entry.tile and "Press to use" or entry.verb and "Press: " .. entry.verb or "Press to choose")
      or inside and "Press to go back" or "Press to close")
    self:showNote()
  end

  ---- Following the head
  function Wheel:follow()
    if not self.right then return end
    local right, up, steady = look()
    if not right then return end
    self.steady = steady
    self.x = self.x + ((right - self.right + 180) % 360 - 180 - self.x) * 0.4      -- a little smoothing
    self.y = self.y + (up - self.up - self.y) * 0.4
    local far, angle, count = math.sqrt(self.x ^ 2 + self.y ^ 2), math.deg(math.atan2(self.x, self.y)) % 360, #self.entries
    local slot
    if self.ready and count > 0 and far >= (self.slot and dead * 0.85 or dead) then      -- a little less to go back, so it does not flicker
      local step = 360 / count
      slot = math.floor((angle + step / 2) / step) % count + 1
      if self.slot and self.slot > 0 and self.slot <= count and slot ~= self.slot then      -- stay on a slice until clearly past its border
        local off = math.abs((angle - (self.slot - 1) * step + 180) % 360 - 180)
        if off < step / 2 + 4 then slot = self.slot end
      end
    end
    -- The dot leaves the middle circle exactly where the dead zone ends. Beyond the rim it moves on slowly, and only
    -- upwards, to the radios above the wheel
    local reach = far < dead and far / dead * HUB or HUB + (far - dead) / BEYOND * (RIM - HUB)
    if reach > RIM then reach = RIM + (reach - RIM) / 2 end
    local x, y = reach * math.sin(math.rad(angle)), reach * math.cos(math.rad(angle))
    -- In the row of radios the head moves the dot straight sideways, and the ends of the row hold it. Only looking
    -- down again leaves the row. A look far to the side of the wheel does not enter it, unless it is far up as well
    local above = self.y - dead - BEYOND       -- degrees above the rim
    local enter = y >= 0.5 and math.abs(x) <= 0.5 or above >= 12
    if self.ready and #self.tiles > 0 and (enter or self.slot and self.slot < 0 and above >= 0) then
      x = math.max(-0.485, math.min(0.485, self.x * SIDEWAYS))
      slot = -math.min(#self.tiles, math.floor((x + 0.5) * #self.tiles) + 1)
      y = math.min(math.max(0.5, RIM + above * SIDEWAYS / 2), 0.5 + (self.top - self.dotSize / 2) / self.size)
    elseif reach > RIM then x, y = x / reach * RIM, y / reach * RIM end
    if slot ~= self.slot then
      self.slot = slot
      if slot then self.keyed = nil end        -- looking at an item takes over from the keys
      self:light()
    end
    self.dot.widget:setPosition(math.floor(self.middle - self.dotSize / 2 + self.size * x), math.floor(self.top + self.middle - self.dotSize / 2 - self.size * y))
  end

  ---- Choosing
  -- The window's key was pressed again. On an item it chooses, in the middle it goes back or closes
  function Wheel:press()
    local entry = self:entry(self:current())
    Log.write(string.format("Wheel: pressed while looking %.0f right and %.0f up, %s", self.x, self.y,
      entry and "on '" .. entry.name .. "'" or self.ready and "in the middle" or "while the menu was not ready"))
    if self.ready and now() - self.changedAt < 0.4 then return end      -- the items changed a moment ago, or a hasty second press
    if entry then self:act(entry) else self:goBack() end
    self:draw()
  end

  function Wheel:act(entry)
    self.keyed, self.changedAt = nil, now()
    if not self.steady then self.right, self.up = look() end      -- the aircraft's movement is unknown, so take a new middle
    if entry.more then self.page = self.page + 1
    elseif entry.tile then self.onEvent("tile", entry.tile)
    else self.onEvent("chosen", entry.index) end
  end

  function Wheel:goBack()
    self.keyed = nil
    if self.ready and self.page > 1 then self.page = self.page - 1
    else self.onEvent("pressed", "leave") end
  end

  -- The radio menu keys. Returns true when the key was used here.
  function Wheel:key(means)
    if not self.ready then return false end
    if (means == "return" or means == 11) and self.page > 1 then self:goBack()
    elseif means == "next" or means == "previous" then
      -- All slices, and then the radios
      local slices, from = #self.entries, self:current()
      local count = slices + #self.tiles
      if count == 0 then return true end
      if from and from < 0 then from = slices - from end
      local to = means == "next" and (from or 0) % count + 1 or ((from or 1) - 2) % count + 1
      self.keyed = to <= slices and to or slices - to
    elseif means == "select" then
      local entry = self:entry(self:current())
      if entry then self:act(entry) end
    else return false end
    self:draw()
    return true
  end
end
