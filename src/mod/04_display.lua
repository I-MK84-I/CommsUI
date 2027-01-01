-- Builds a window from a description, with DCS's own window toolkit.
-- A description has a title, a width and parts from top to bottom: list, pair of lists, tiles, text or buttons.
Display.__index = Display

do
  local COLOUR, px = Look.COLOUR, Look.px
  local HEADER, MARGIN, ROW, LINE, BUTTON = 26, 12, 26, 19, 30
  local ui, loaded = {}, nil
  Display.toolkit = ui

  function Display.load()
    if loaded ~= nil then return loaded end
    loaded = true
    for name, module in pairs({ gui = "dxgui", Window = "Window", Static = "Static", Button = "Button", Skin = "Skin", Input = "Input" }) do
      local ok, found = pcall(require, module)
      if ok and type(found) == "table" then ui[name] = found
      else
        Log.write((name == "Input" and "NOTE" or "ERROR") .. ": DCS's '" .. module .. "' is not available: " .. tostring(found))
        if name ~= "Input" then loaded = false end
      end
    end
    return loaded
  end

  local function put(parent, widget, x, y, w, h, skin)
    widget:setBounds(x, y, w, h)
    if skin then widget:setSkin(skin) end
    parent:insertWidget(widget)
    return widget
  end

  -- Changes a widget only when something is different
  local function show(cell, text, skin)
    if cell.text ~= text then cell.text = text; cell.widget:setText(text) end
    if cell.skin ~= skin then cell.skin = skin; cell.widget:setSkin(skin) end
  end

  local function heightOf(part)
    if part.type == "list" then return ROW * (part.visibleRows + 1) end
    if part.type == "pair" then return ROW * (part.left.visibleRows + 1) end
    if part.type == "tiles" then return ROW * 2 end
    if part.type == "text" then return LINE * part.lines end
    return BUTTON
  end

  -- onEvent(event, value, list): "chosen" with a row number and the list's id, "page" with -1 or 1,
  -- "pressed" with a button's id, "tile" with a number
  function Display.new(description, onEvent)
    local d = setmetatable({ onEvent = onEvent, lists = {}, texts = {}, buttons = {}, tiles = {}, labels = {} }, Display)
    local screenW, screenH = ui.gui.GetWindowSize()
    Look.fitTo(screenH)
    local height = MARGIN
    for _, part in ipairs(description.parts) do height = height + heightOf(part) + MARGIN end
    local width, total = px(description.width), px(height) + px(HEADER)

    local window = ui.Window.new(math.floor((screenW - width) / 2), math.floor((screenH - total) / 2), width, total, description.title)
    window:setSkin(Look.frame(ui.Skin.windowSkin(), px(HEADER)))
    window:setVisible(false)
    window:setDraggable(true)
    window:setResizable(false)
    window.onClose = function() d.onEvent("pressed", "close") end
    d.window, d.width, d.height = window, width, total

    local y = px(MARGIN)
    for _, part in ipairs(description.parts) do
      d["build_" .. part.type](d, part, px(MARGIN), y, px(description.width - 2 * MARGIN))
      y = y + px(heightOf(part)) + px(MARGIN)
    end
    return d
  end

  function Display:build_list(part, x, y, width)
    local list = { part = part, rows = {}, items = {}, top = 1, chosen = 1 }
    local places, total = {}, 0
    for _, column in ipairs(part.columns) do total = total + column.share end
    local at = x
    for i, column in ipairs(part.columns) do
      local w = i == #part.columns and x + width - at or math.floor(width * column.share / total)
      places[i] = { x = at, w = w }
      put(self.window, ui.Static.new(column.title), at, y, w, px(ROW), Look.flat("Static", COLOUR.header, COLOUR.muted, true, 12, column.align))
      at = at + w
    end
    for r = 1, part.visibleRows do
      local row = {}
      for i in ipairs(part.columns) do
        local button = put(self.window, ui.Button.new(""), places[i].x, y + px(ROW) * r, places[i].w, px(ROW))
        button.onChange = function()
          local index = list.top + r - 1
          if list.items[index] then self.onEvent("chosen", index, part.id) end
        end
        row[i] = { widget = button }
      end
      list.rows[r] = row
    end
    safely("the mouse wheel", function()
      self.window:addMouseWheelCallback(function(_, _, _, clicks)
        self.onEvent("page", (tonumber(clicks) or 0) > 0 and -1 or 1)
        return true
      end)
    end)
    self.lists[part.id] = list
  end

  -- Two lists beside each other
  function Display:build_pair(part, x, y, width)
    local gap = px(MARGIN)
    local first = math.floor((width - gap) * part.share / 100)
    self:build_list(part.left, x, y, first)
    self:build_list(part.right, x + first + gap, y, width - gap - first)
  end

  -- A row of equal fields, each with a name above and a value below. Both halves can be clicked.
  function Display:build_tiles(part, x, y, width)
    local gap = px(8)
    local w = math.floor((width - gap * (part.count - 1)) / part.count)
    for i = 1, part.count do
      local tile = {}
      for half = 1, 2 do
        local button = put(self.window, ui.Button.new(""), x + (i - 1) * (w + gap), y + (half - 1) * px(ROW), w, px(ROW))
        button.onChange = function() self.onEvent("tile", i) end
        tile[half] = { widget = button, text = "" }
      end
      self.tiles[i] = tile
    end
  end

  function Display:setTile(i, name, value, chosen, focused, on)
    local back = chosen and COLOUR.rowChosen or COLOUR.rowAlt
    show(self.tiles[i][1], focused and ">  " .. name .. "  <" or name, Look.flat("Button", back, focused and COLOUR.accent or COLOUR.text, true, 13, "middle"))
    show(self.tiles[i][2], value, Look.flat("Button", back, on and COLOUR.text or COLOUR.muted, false, 13, "middle"))
  end

  function Display:build_text(part, x, y, width)
    local cells, skin = {}, Look.flat("Static", COLOUR.clear, COLOUR[part.colour or "text"], false, 13)
    for i = 1, part.lines do
      cells[i] = { widget = put(self.window, ui.Static.new(""), x, y + px(LINE) * (i - 1), width, px(LINE), skin), skin = skin, text = "" }
    end
    self.texts[part.id] = cells
  end

  -- Without a width the buttons are placed at the right, with one they start at the left
  function Display:build_buttons(part, x, y, width)
    local w, gap = px(part.width or 118), px(part.gap or 10)
    local at = part.width and x or x + width - #part.items * w - (#part.items - 1) * gap
    for _, item in ipairs(part.items) do
      local mine = item.width and px(item.width) or w
      local button = put(self.window, ui.Button.new(item.text), at, y, mine, px(BUTTON), Look.button(item.marked))
      button.onChange = function() self.onEvent("pressed", item.id) end
      self.buttons[item.id] = { widget = button, text = item.text, key = item.key, on = true, marked = item.marked == true }
      at = at + mine + gap
    end
  end

  function Display:drawList(id)
    local list = self.lists[id]
    for r, row in ipairs(list.rows) do
      local index = list.top + r - 1
      local item = list.items[index]
      local back = item and index == list.chosen and COLOUR.rowChosen or r % 2 == 0 and COLOUR.rowAlt or COLOUR.row
      for i, column in ipairs(list.part.columns) do
        local text = ""
        if item and column.id == "key" then text = r <= (list.part.keyed or 99) and self.labels[item.number or r] or ""
        elseif item then text = tostring(item[column.id] or "") end
        show(row[i], text, Look.flat("Button", back, COLOUR[column.colours and column.colours[text] or column.colour or "text"], false, 13, column.align))
      end
    end
  end

  -- Shows these items, with one of them chosen, on the page where it is
  function Display:setItems(id, items, chosen)
    local list = self.lists[id]
    list.items = items
    list.chosen = math.max(1, math.min(chosen or 1, #items))
    list.top = math.floor((list.chosen - 1) / #list.rows) * #list.rows + 1
    self:drawList(id)
  end

  function Display:hasPage(id, by)
    local list = self.lists[id]
    if by > 0 then return list.top + #list.rows <= #list.items end
    return list.top > 1
  end

  function Display:setLines(id, lines)
    for i, cell in ipairs(self.texts[id]) do show(cell, lines[i] or "", cell.skin) end
  end

  -- "key" is the number of the radio menu key that presses this button. Its name is shown on the button.
  function Display:setButton(id, text, on, marked)
    local b = self.buttons[id]
    if marked ~= nil and b.marked ~= marked then b.marked = marked; b.widget:setSkin(Look.button(marked)) end
    local label = b.key and self.labels[b.key]
    if label then text = label .. "   " .. text end
    if b.text ~= text then b.text = text; b.widget:setText(text) end
    if b.on ~= on then b.on = on; b.widget:setEnabled(on) end
  end

  function Display:setVisible(visible)
    if visible then
      self.window:setVisible(true)
      self.window:setHasCursor(true)
    else
      self.window:setHasCursor(false)
      self.window:setVisible(false)
    end
  end

  -- A small text at the top edge of the screen, for news when no window is open. It takes no mouse and no keys, and
  -- goes away by itself. It is only as wide as its text, so it hides as little as possible
  local LINES, LETTER, HIGH = 2, 8, 20
  local strip
  function Display.showStrip(lines, seconds)
    local px, COLOUR = Look.px, Look.COLOUR
    local screenW, screenH = ui.gui.GetWindowSize()
    if not strip then
      Look.fitTo(screenH)
      strip = { cells = {} }
      strip.window = ui.Window.new(0, 0, 10, px(HIGH) * LINES, "")
      local skin = ui.Skin.windowSkinTransparent()
      skin.skinData.params.headerHeight = 0
      strip.window:setSkin(skin)
      strip.window:setVisible(false)
      strip.window:setHasCursor(false)
      for i = 1, LINES do
        strip.cells[i] = ui.Static.new("")
        strip.cells[i]:setSkin(Look.flat("Static", COLOUR.header, i == 1 and COLOUR.text or COLOUR.accent, false, 12, "middle"))
        strip.window:insertWidget(strip.cells[i])
      end
    end
    local longest = 0
    for i = 1, LINES do longest = math.max(longest, #(lines[i] or "")) end
    local width, high = math.min(screenW, px(longest * LETTER + 24)), px(HIGH)
    strip.window:setBounds(math.floor((screenW - width) / 2), 0, width, high * LINES)
    for i, cell in ipairs(strip.cells) do
      cell:setBounds(0, (i - 1) * high, width, high)
      cell:setText(lines[i] or "")
      cell:setVisible(lines[i] ~= nil)
    end
    if not strip.until_ then Display.showThrough(strip.window, true) end
    strip.until_ = now() + seconds
  end
  function Display.hideStrip()
    if strip and strip.until_ then strip.until_ = nil; Display.showThrough(strip.window, false) end
  end
  function Display.stripFrame()
    if strip and strip.until_ and now() >= strip.until_ then Display.hideStrip() end
  end

  -- For windows that take no mouse. DCS keeps its own list of windows that the mouse goes through, and does not clean it
  -- when DCS closes: a window still on it then crashes DCS on the way to the desktop (seen on 1 January 2027).
  -- So such a window is only on that list while it can be seen.
  function Display.showThrough(window, visible)
    if visible then
      window:setTransparentForUserInput(true)
      window:setVisible(true)
    else
      window:setVisible(false)
      window:setTransparentForUserInput(false)
    end
  end

  -- An invisible window that only hears keys. It is hidden between missions
  function Display.listener()
    local window = ui.Window.new(0, 0, 1, 1, "")
    local skin = ui.Skin.windowSkinTransparent()
    skin.skinData.params.headerHeight = 0
    window:setSkin(skin)
    window:setHasCursor(false)
    return window
  end
end
