-- The player's side: shows the windows a server offers, and sends clicks.
-- Everything the server sends is only ever treated as data, and cut to size.
do
  local COLOUR = Look.COLOUR
  local ANSWER_TIME, TRIES = 3, 3
  local MAX = { windows = 20, rows = 500, columns = 7, pages = 7, buttons = 3, details = 8 }
  local active, server = false, nil              -- server: what the server told us about itself
  local offered, order = {}, {}                  -- the windows of this server, by id and in order
  local displays, screens = {}, {}
  local pending, clickNumber = nil, 0
  local job                                      -- "Unload everything", while it is busy
  local counts = {}

  function Player.active() return active end
  -- Does this server want the comms key to open our Radio window?
  function Player.takesComms() return active and server ~= nil and server.comms == true and not server.problem end

  ---------------------------------------------------------------------------
  -- A window from the server
  ---------------------------------------------------------------------------
  local function chosenRow(w) return w.chosenId and w.byId[w.chosenId] end

  local function draw(w)
    local d = w.screen.display
    local items, chosen, perPage = {}, 1, {}
    for i in ipairs(w.pages) do perPage[i] = 0 end
    w.view = {}
    for _, id in ipairs(w.order) do
      local row = w.byId[id]
      if perPage[row.page] and not row.extra then perPage[row.page] = perPage[row.page] + 1 end
      if #w.pages == 0 or row.page == w.page then
        w.view[#w.view + 1], items[#items + 1] = id, row.cells
        if id == w.chosenId then chosen = #items end
      end
    end
    for i, name in ipairs(w.pages) do
      local text = name .. ((perPage[i] > 0 or #w.pages <= 3) and " (" .. perPage[i] .. ")" or "")
      if w.onTabs and i == w.page then text = "> " .. text end
      d:setButton("page" .. i, text, true, i == w.page)
    end
    if #w.pages > 3 then d:setButton("tabback", "<", true); d:setButton("tabnext", ">", true) end
    if w.hasStatus then d:setLines("status", { w.status or "" }) end
    d:setItems("rows", items, chosen)
    if w.chosenId ~= w.view[chosen] then w.sure = nil end          -- the row went away while we asked "are you sure?"
    w.chosenId = w.view[chosen]

    local row = chosenRow(w)
    if w.sure and not (row and row.buttons[w.sure] and row.buttons[w.sure].on) then w.sure = nil end
    d:setLines("details", row and row.details or {})
    local message = w.note
    for i = 1, w.buttons do
      local state = row and row.buttons[i] or { text = "-", on = false }
      local text, on = state.text, state.on and not pending and (not w.sure or w.sure == i)
      if pending and pending.button == i then text = "Wait..." elseif w.sure == i then text = "Yes" end
      d:setButton("action" .. i, text, on)
      if message == "" and i == 1 and not state.on and state.why then message = state.why end
    end
    if pending then message = "Waiting for the server..."
    elseif not w.loaded then message = "Loading..."
    elseif w.sure then message = row.buttons[w.sure].sure
    elseif w.onTabs then message = "Next and Previous change the tab. Select goes to the list."
    elseif #w.view == 0 and message == "" then message = "Nothing to show right now." end
    d:setLines("message", { message })
    d:setButton("more", "More", not w.sure and d:hasPage("rows", 1))
    d:setButton("back", w.sure and "No" or "Back", w.sure ~= nil or d:hasPage("rows", -1) or Windows.fromList)
    d:setButton("close", "Close", true)
  end

  -- The server stops sending this window's rows, unless "Unload everything" still needs them
  local function closeAtServer(w)
    if active and not (job and job.w == w) then Link.toServer({ k = "close", w = w.id }) end
  end

  local drawWheel
  local function redraw(w)
    if w.screen and Windows.open() == w.screen then if w.screen.wheel then drawWheel(w) else draw(w) end end
  end

  local function chooseIndex(w, index)
    if not w.view[index] then return end
    w.note, w.sure, w.chosenId = "", nil, w.view[index]
    draw(w)
  end

  local function turnPage(w, by)
    local rows = w.screen.display.lists.rows
    if w.screen.display:hasPage("rows", by) then chooseIndex(w, math.max(1, rows.top + by * #rows.rows)) end
  end

  local function showTab(w, number)
    w.note, w.sure, w.page, w.chosenId = "", nil, (number - 1) % #w.pages + 1, nil
    draw(w)
  end

  local function pressAction(w, number)
    local row = chosenRow(w)
    local state = row and row.buttons[number]
    if pending or not state or w.sure and w.sure ~= number then return end
    if not state.on then                         -- the key of a greyed button says why it is grey
      if state.why then w.note = state.why; redraw(w) end
      return
    end
    if state.sure and not w.sure then w.sure, w.note = number, ""; return redraw(w) end
    w.sure, w.note = nil, ""
    clickNumber = clickNumber + 1
    counts.clicks = counts.clicks + 1
    pending = { window = w, button = number, tries = 1, at = now(), first = now(),
      message = { k = "click", c = clickNumber, w = w.id, row = row.id, button = number } }
    Log.write("Click " .. clickNumber .. ": '" .. state.text .. "' on '" .. tostring(row.cells[1]) .. "'")
    Link.toServer(pending.message)
    redraw(w)
  end

  local function press(w, id)
    if id == "more" then turnPage(w, 1)
    elseif id == "back" then
      if w.sure then w.sure = nil; draw(w)
      elseif w.screen.display:hasPage("rows", -1) then turnPage(w, -1)
      else Windows.backToList() end
    elseif id == "tabback" or id == "tabnext" then showTab(w, w.page + (id == "tabnext" and 1 or -1))
    elseif id:match("^page%d$") then w.onTabs = false; showTab(w, tonumber(id:sub(5)))
    else pressAction(w, tonumber(id:match("^action(%d)$")) or 0) end
  end

  local function onKey(w, means)
    local d = w.screen.display
    local rows = d.lists.rows
    if w.sure and means ~= "select" and means ~= "return" and type(means) ~= "number" then return end
    -- Previous on the first item goes up to the tabs. There, Next and Previous change the tab.
    if w.onTabs then
      if means == "next" or means == "previous" then return showTab(w, w.page + (means == "next" and 1 or -1)) end
      w.onTabs = false
      draw(w)
      if means == "select" then return end
    elseif means == "previous" and #w.pages > 0 and rows.chosen <= 1 then
      w.onTabs = true
      return draw(w)
    end
    if means == "previous" or means == "next" then
      if #w.view > 0 then chooseIndex(w, (rows.chosen - 1 + (means == "next" and 1 or -1)) % #w.view + 1) end
    elseif means == "select" then pressAction(w, w.sure or 1)
    elseif means == "return" then
      if w.sure then press(w, "back") elseif not Windows.backToList() then Windows.close("Return") end
    elseif means <= (rows.part.keyed or #rows.rows) then chooseIndex(w, rows.top + means - 1)
    else
      for id, button in pairs(d.buttons) do
        if button.key == means then
          if id == "close" then return Windows.close("Close") end
          return press(w, id)
        end
      end
    end
  end

  -- Keys F1 and up choose a row, the last ones before F10 press the buttons and change the tab
  local function describe(w)
    local tabs, many = #w.pages, #w.pages > 3
    local keyed = 9 - math.max(1, w.buttons) - math.min(3, tabs)
    local columns, items, parts = { { id = "key", title = "", share = 8, colour = "muted" } }, {}, {}
    for i, column in ipairs(w.columns) do
      columns[i + 1] = { id = i, title = column.title, share = column.width, align = column.middle and "middle" or nil, colours = column.colours }
    end
    for i = 1, w.buttons do items[i] = { id = "action" .. i, text = "-", key = 9 - w.buttons + i, marked = i == 1 } end
    items[#items + 1] = { id = "more", text = "More", key = 10 }
    items[#items + 1] = { id = "back", text = "Back", key = 11 }
    items[#items + 1] = { id = "close", text = "Close", key = 12 }
    if tabs > 0 then
      local pages = {}
      for i, name in ipairs(w.pages) do pages[i] = { id = "page" .. i, text = name, key = not many and keyed + i or nil } end
      parts[1] = { type = "buttons", id = "pages", items = pages, width = 196 }
      if many then
        table.insert(pages, 1, { id = "tabback", text = "<", key = keyed + 1, width = 58 })
        pages[#pages + 1] = { id = "tabnext", text = ">", key = keyed + 2, width = 58 }
        parts[1].width, parts[1].gap = math.floor((810 - 24 - 2 * 58 - (tabs + 1) * 4) / tabs), 4
      end
    end
    if w.hasStatus then parts[#parts + 1] = { type = "text", id = "status", lines = 1, colour = "muted" } end
    parts[#parts + 1] = { type = "list", id = "rows", visibleRows = tabs > 0 and 8 or keyed, keyed = keyed, columns = columns }
    parts[#parts + 1] = { type = "text", id = "details", lines = w.details }
    parts[#parts + 1] = { type = "text", id = "message", lines = 1, colour = "accent" }
    parts[#parts + 1] = { type = "buttons", id = "buttons", items = items }
    return { title = w.title, width = many and 810 or 680, parts = parts }
  end

  ---------------------------------------------------------------------------
  -- The Cargo window as a wheel, for use in a hover. First its tabs, then the lines of one tab. It is made from what
  -- the server sends for the list, so the server and the mission know nothing about it.
  ---------------------------------------------------------------------------
  local REOPEN = 60                              -- seconds in which it opens again on the same tab
  local NEWS = 5                                 -- seconds
  local FIRST = 4                                -- "On board" is on top, because unloading is done in the air

  local function lines(w, page)
    local list = {}
    for _, id in ipairs(w.order) do if w.byId[id].page == page then list[#list + 1] = w.byId[id] end end
    return list
  end
  local function isGroup(row) return row.id:sub(1, 6) == "group:" end      -- a line that opens a group of crates
  local function wayBack(w)
    for _, row in ipairs(lines(w, w.page)) do if row.id == "back" then return row end end
  end

  function drawWheel(w)
    local d, items = w.screen.display, {}
    w.choices = {}
    if w.inPage and #lines(w, w.page) == 0 and w.loaded and not pending and not w.closeAt then w.inPage = false end
    if not w.inPage then
      for i = 1, #w.pages do
        local page = (i + math.min(FIRST, #w.pages) - 2) % #w.pages + 1
        local count = 0
        for _, row in ipairs(lines(w, page)) do if not row.extra then count = count + 1 end end
        local empty = #lines(w, page) == 0
        items[i], w.choices[i] = { number = i, w.pages[page] .. (empty and "" or " (" .. count .. ")"), opens = true, off = empty, tip = empty and "Nothing here right now." or nil }, page
      end
    else
      local verbs, different, last = {}, 0, nil
      for _, row in ipairs(lines(w, w.page)) do
        local verb = row.buttons[1] and row.buttons[1].text or ""
        if row.id ~= "back" and not isGroup(row) and verb ~= last then different, last = different + 1, verb end
      end
      for _, row in ipairs(lines(w, w.page)) do
        if row.id ~= "back" then
          local button, group = row.buttons[1] or { text = "", on = false }, isGroup(row)
          local name, amount = row.cells[1] or "", row.cells[3] or ""
          if different > 1 and not group and name:sub(1, #button.text) ~= button.text then name = button.text .. ": " .. name end
          local tip = not button.on and button.why or row.details[1]
          items[#items + 1] = { number = #items + 1, name .. (amount ~= "" and " (" .. amount .. ")" or ""), opens = group, off = not button.on, verb = button.text, tip = tip ~= name and tip or nil }
          w.choices[#items] = row
        end
      end
    end
    -- News, such as a refusal, is more important than the hint of the lit slice, for a few seconds
    if w.note ~= w.lastNote then w.lastNote, w.newsUntil = w.note, now() + NEWS end
    d.important = pending ~= nil or w.note ~= "" and w.newsUntil ~= nil
    d.ready, d.first = w.loaded and not pending and not w.closeAt, not w.inPage
    d.place = w.inPage and "page" .. w.page .. (wayBack(w) and wayBack(w).cells[2] or "") or "top"
    d.title = w.inPage and (wayBack(w) and wayBack(w).cells[2] or w.pages[w.page]) or w.title
    d:setLines("message", { pending and "Waiting for the server..." or not w.loaded and "Loading..." or w.note ~= "" and w.note or w.status or "" })
    d:setItems("rows", items)
  end

  local function clickRow(w, row)
    w.chosenId, w.toGroup = row.id, isGroup(row) or row.id == "back"
    pressAction(w, 1)
  end

  local function wheelChose(w, index)
    local choice = w.choices[index]
    if not choice then return end
    if not w.inPage then
      if #lines(w, choice) == 0 then w.note = "Nothing here right now." else w.inPage, w.page, w.note = true, choice, "" end
      return redraw(w)
    end
    clickRow(w, choice)
  end

  local function wheelBack(w)
    if pending or w.closeAt then return end
    w.note = ""
    if not w.inPage then
      if not Windows.backToList() then Windows.close("Back") end
      return
    end
    local back = wayBack(w)
    if back then return clickRow(w, back) end
    w.inPage = false
    redraw(w)
  end

  local function wheelKey(w, means)
    if w.screen.display:key(means) then return end
    if means == 12 then Windows.close("Close")
    elseif means == 11 or means == "return" then wheelBack(w)
    elseif type(means) == "number" and w.screen.display.ready then wheelChose(w, means) end
  end

  local function openWheel(w, size)
    w.wheels = w.wheels or {}
    if not w.wheels[size] then
      local screen = { id = w.id, wheel = true, temporary = true }
      screen.display = Wheel.new(w.title, 0, size, function(event, value)
        safely("the wheel", function() if event == "chosen" then wheelChose(w, value) else wheelBack(w) end end)
      end)
      screen.draw = function() drawWheel(w) end
      screen.key = function(means) wheelKey(w, means) end
      screen.event = function() end
      screen.frame = function()
        if w.closeAt and now() >= w.closeAt then return Windows.close("done") end
        if w.newsUntil and now() >= w.newsUntil then
          w.newsUntil, w.note = nil, ""
          drawWheel(w)
        end
        screen.display:follow()
      end
      screen.closed = function() w.closeAt = nil; closeAtServer(w) end
      w.wheels[size] = screen
    end
    w.screen = w.wheels[size]
    w.inPage = w.again ~= nil and now() - w.again.at < REOPEN
    if w.inPage then w.page = w.again.page end
    w.again, w.closeAt, w.lastNote, w.choices = nil, nil, nil, {}
  end

  local function openWindow(w)
    local size = w.id == "cargo" and w.buttons == 1 and #w.pages > 0 and Wheel.use("cargo")
    if size then openWheel(w, size)
    elseif not w.list then
      local key = net.lua2json({ w.id, w.title, w.columns, w.buttons, w.details, w.pages, w.hasStatus })
      displays[key] = displays[key] or Display.new(describe(w), function(...) safely("a window event", Windows.listen, ...) end)
      w.list = { id = w.id, display = displays[key],
        draw   = function() draw(w) end,
        key    = function(means) onKey(w, means) end,
        event  = function(event, value)
          if event == "chosen" then chooseIndex(w, value) elseif event == "page" then turnPage(w, value) else press(w, value) end
        end,
        closed = function() w.sure = nil; closeAtServer(w) end }
    end
    if not size then w.screen = w.list end
    w.note, w.loaded, w.onTabs, w.sure, w.openedAt = "", false, false, nil, now()
    counts.opened = counts.opened + 1
    Link.toServer({ k = "open", w = w.id })
    Windows.show(w.screen)
  end

  ---------------------------------------------------------------------------
  -- The list of all windows. Every window can be opened from here, so mission
  -- makers never have to choose a key.
  ---------------------------------------------------------------------------
  local BUILT_IN = { { id = "f10", title = "F10 menu" }, { id = "radio", title = "Radio" }, { id = "crew", title = "Ground crew" }, { id = "cargo", title = "CTLD" } }
  local CTLD_MENU = { id = "ctld", title = "CTLD menu" }      -- beside the mission's own Cargo window, for what that one does not have
  local NAMES = { tasking = "Tasking" }

  -- Opens a window of the mission or one of our own, which work on any server
  local function openAny(id)
    if offered[id] then openWindow(offered[id])
    elseif id == "cargo" or id == "ctld" then Ctld.show()
    else MenuWindow.show(id) end
  end

  local function everything()
    local all = {}
    for i, id in ipairs(order) do all[i] = { id = id, title = offered[id].title } end
    for _, one in ipairs(BUILT_IN) do if not offered[one.id] then all[#all + 1] = one end end
    if offered.cargo and not offered.ctld then all[#all + 1] = CTLD_MENU end
    return all
  end

  local function openList()
    local s = screens.list
    if not s then
      s = { id = "list", chosen = 1 }
      s.display = Display.new({ title = "COMMSUI WINDOWS", width = 460, parts = {
        { type = "list", id = "rows", visibleRows = 9, columns = {
          { id = "key", title = "", share = 12, colour = "muted" }, { id = 1, title = "Window", share = 60 }, { id = 2, title = "Its own key", share = 40, colour = "muted" } } },
        { type = "text", id = "problem", lines = 2, colour = "accent" },
        { type = "buttons", id = "buttons", items = { { id = "open", text = "Open", marked = true }, { id = "more", text = "More", key = 10 },
          { id = "back", text = "Back", key = 11 }, { id = "close", text = "Close", key = 12 } }, gap = 6, width = 104 } } },
        function(...) safely("a window event", Windows.listen, ...) end)
      s.draw = function()
        local items = {}
        s.all = everything()
        for i, one in ipairs(s.all) do items[i] = { one.title, Windows.keyFor(one.id) or "-" } end
        s.display:setLines("problem", server and server.problem and { server.problem, server.advice } or {})
        s.display:setItems("rows", items, s.chosen)
        s.display:setButton("open", "Open", #items > 0)
        s.display:setButton("more", "More", s.display:hasPage("rows", 1))
        s.display:setButton("back", "Back", s.display:hasPage("rows", -1))
        s.display:setButton("close", "Close", true)
      end
      local function go(index)
        local one = s.all[index]
        if not one then return end
        Windows.close("a choice")
        Windows.fromList = true
        openAny(one.id)
      end
      local function page(by)
        local rows = s.display.lists.rows
        if s.display:hasPage("rows", by) then s.chosen = math.max(1, rows.top + by * #rows.rows); s.draw() end
      end
      s.event = function(event, value)
        if event == "chosen" then
          s.chosen = value; go(value)
        elseif event == "page" then page(value)
        elseif value == "open" then go(s.chosen)
        elseif value == "more" then page(1)
        elseif value == "back" then page(-1) end
      end
      s.key = function(means)
        if means == "next" or means == "previous" then
          s.chosen = (s.chosen - 1 + (means == "next" and 1 or -1)) % #s.all + 1
          s.draw()
        elseif means == "select" then go(s.chosen)
        elseif means == "return" or means == 12 then Windows.close("Close")
        elseif means == 10 then page(1)
        elseif means == 11 then page(-1)
        elseif means <= 9 then go(s.display.lists.rows.top + means - 1) end
      end
      screens.list = s
    end
    s.chosen = math.min(s.chosen, #everything())
    Windows.show(s)
  end

  ---------------------------------------------------------------------------
  -- "Unload everything": one key, without a window. It presses "Unload" for all that is on board, one by one, so the
  -- cargo script's own rules stay in force. The server and the mission only see ordinary clicks.
  ---------------------------------------------------------------------------
  local MOST_OF_ONE, WAIT = 20, 5                -- clicks for one kind of cargo, and seconds to wait for the list
  local lastUnload = -10

  local function news(lines, seconds)
    for i, line in ipairs(lines) do if #line > 110 then lines[i] = line:sub(1, 107):gsub("[\192-\255]?[\128-\191]*$", "") .. "..." end end
    Log.write("Unload everything: " .. table.concat(lines, " / "))
    Display.showStrip(lines, seconds or 6)
  end

  local function aboard(w)
    local list = {}
    for _, id in ipairs(w.order) do
      if id:match("^%d+unload:") then list[#list + 1] = w.byId[id] end
    end
    return list
  end
  local function nameOf(row)
    local amount = row.cells[3] or ""
    return row.cells[1] .. ((amount == "" or amount == "1") and "" or " (" .. amount .. ")")
  end

  local function finish(problem)
    local w, before, why = job.w, job.before, job.why
    job = nil
    if not (w.screen and Windows.open() == w.screen) then closeAtServer(w) end
    local out, left, reason, still = {}, {}, nil, {}
    for _, row in ipairs(aboard(w)) do
      still[row.id] = row
      left[#left + 1] = nameOf(row)
      reason = reason or why[row.id] or row.buttons[1] and row.buttons[1].why
    end
    for _, row in ipairs(before or {}) do
      if not still[row.id] then out[#out + 1] = nameOf(row)
      elseif (still[row.id].cells[3] or "") ~= (row.cells[3] or "") then out[#out + 1] = "some of " .. row.cells[1] end
    end
    if before and #before == 0 then
      -- "Nothing on board", or that the player has no aircraft
      return news({ ((w.status or "") .. "     "):match("^(.-)%s%s%s") }, 3)
    end
    reason = problem or reason or "It did not work."
    if #out == 0 then return news({ "Not unloaded. " .. reason }) end
    local lines = { "Unloaded: " .. table.concat(out, ", ") }
    if #left == 0 then return news(lines, 3) end
    lines[2] = "Still on board: " .. table.concat(left, ", ") .. ". " .. reason
    news(lines)
  end

  local function work()
    local w = job.w
    if not job.told and now() - job.at > 1 then  -- only when it takes long
      job.told = true
      Display.showStrip({ "Unloading..." }, 15)
    end
    if pending then return end
    if not w.loaded then
      if now() - job.at > WAIT then finish("No response from the server, try again.") end
      return
    end
    local rows = aboard(w)
    job.before = job.before or rows
    for _, row in ipairs(rows) do
      local button = row.buttons[1]
      if button and button.on and not button.sure and not job.why[row.id] and (job.done[row.id] or 0) < MOST_OF_ONE then
        job.done[row.id] = (job.done[row.id] or 0) + 1
        clickNumber = clickNumber + 1
        counts.clicks = counts.clicks + 1
        pending = { window = w, button = 1, tries = 1, at = now(), first = now(), job = job,
          message = { k = "click", c = clickNumber, w = w.id, row = row.id, button = 1 } }
        Log.write("Click " .. clickNumber .. ": '" .. button.text .. "' on '" .. row.cells[1] .. "', for everything")
        return Link.toServer(pending.message)
      end
    end
    finish()
  end

  function Player.unloadAll()
    local t = now()
    local held = t - lastUnload < 1              -- a key that is held down repeats itself
    lastUnload = t
    if job or held then return end
    if server and server.problem then return news({ server.problem, server.advice }) end
    local w = offered.cargo
    if not w then return news({ "This mission does not offer the Cargo window. Use the CTLD window to unload." }) end
    if pending then return news({ "Still busy with your last choice, try again." }) end
    job = { w = w, at = t, done = {}, why = {} }
    if not (w.screen and Windows.open() == w.screen) then
      w.loaded, w.openedAt = false, t
      Link.toServer({ k = "open", w = w.id })
    end
  end

  -- "which" is "list" or the id of a window
  function Player.show(which)
    Windows.fromList = false
    if which == "list" then return openList() end
    if which ~= "tasking" or offered[which] then return openAny(which) end
    local name = NAMES[which]
    if server and server.problem then return Windows.message(which, name, server.problem, server.advice) end
    Windows.message(which, name, "This mission has not offered a " .. name .. " window.")
  end

  ---------------------------------------------------------------------------
  -- Messages from the server
  ---------------------------------------------------------------------------
  local receive = {}

  function receive.hello(m)
    local version = plainText(m.version, 20)
    local new = { version = version, comms = m.comms == true }
    if tonumber(m.protocol) ~= PROTOCOL then
      new.problem = "Your CommsUI is version " .. VERSION .. ", but this server uses version " .. version .. "."
      new.advice = "Install version " .. version .. " and restart DCS."
      Link.toServer({ k = "wrong", version = VERSION, protocol = PROTOCOL })
    elseif m.problem then new.problem, new.advice = plainText(m.problem, 100), m.advice and plainText(m.advice, 100) or nil
    else Link.toServer({ k = "ready", version = VERSION, protocol = PROTOCOL }) end
    if not server or server.problem ~= new.problem then
      Log.write("The server uses CommsUI " .. version .. (new.problem and ". PROBLEM: " .. new.problem or ". Versions match"))
    end
    if new.comms and not (server and server.comms) then Log.write("On this server the comms key opens CommsUI") end
    server = new
  end

  function receive.window(m)
    local id = plainText(m.w, 40)
    if id == "" or offered[id] or #order >= MAX.windows then return end
    local w = { id = id, title = plainText(m.title, 60), columns = {}, pages = {}, page = 1, view = {}, byId = {}, order = {}, note = "",
      hasStatus = m.status == true, buttons = math.max(0, math.min(MAX.buttons, math.floor(tonumber(m.buttons) or 0))),
      details = math.max(1, math.min(MAX.details, math.floor(tonumber(m.details) or 4))) }
    for i, column in ipairs(asTable(m.columns)) do
      if i > MAX.columns then break end
      column = asTable(column)
      local colours = {}
      for text, colour in pairs(asTable(column.colours)) do
        if COLOUR[colour] then colours[plainText(text, 40)] = colour end
      end
      w.columns[i] = { title = plainText(column.title, 40), width = math.max(1, math.min(100, tonumber(column.width) or 20)),
        middle = column.middle == true, colours = colours }
    end
    for i, name in ipairs(asTable(m.pages)) do if i <= MAX.pages then w.pages[i] = plainText(name, 16) end end
    if #w.columns == 0 then return end
    offered[id], order[#order + 1] = w, id
    Log.write("Window '" .. w.title .. "' is available")
  end

  local function cleanRow(row)
    local clean = { id = plainText(row.id, 60), page = tonumber(row.page) or 1, extra = row.extra == true, cells = {}, details = {}, buttons = {} }
    for i, cell in ipairs(asTable(row.cells)) do if i <= MAX.columns then clean.cells[i] = plainText(cell, 60) end end
    for i, line in ipairs(asTable(row.details)) do if i <= MAX.details then clean.details[i] = plainText(line, 120) end end
    for i, b in ipairs(asTable(row.buttons)) do
      b = asTable(b)
      if i <= MAX.buttons then
        clean.buttons[i] = { text = plainText(b.text, 14), on = b.on == true, why = b.why and plainText(b.why, 100), sure = b.sure and plainText(b.sure, 100) }
      end
    end
    return clean
  end

  -- The first message holds every row, later ones only what changed. "last" ends a set of messages.
  function receive.rows(m)
    local w = offered[plainText(m.w, 40)]
    if not w then return end
    if m.fresh then w.byId = {} end
    for _, row in ipairs(asTable(m.rows)) do
      local clean = cleanRow(asTable(row))
      w.byId[clean.id] = clean
    end
    if m.last ~= true then return end
    local ids, kept = {}, {}
    for i, id in ipairs(asTable(m.order)) do
      id = plainText(id, 60)
      if i <= MAX.rows and w.byId[id] and not kept[id] then ids[#ids + 1], kept[id] = id, w.byId[id] end
    end
    w.order, w.byId = ids, kept
    if m.status then w.status = plainText(m.status, 120) end
    if w.loaded then counts.updates = counts.updates + 1
    elseif w.openedAt then
      w.loaded = true
      Log.once(string.format("'%s' was filled with %d rows, %d ms after opening", w.title, #ids, (now() - w.openedAt) * 1000))
    end
    redraw(w)
  end

  function receive.reply(m)
    if not pending or m.c ~= pending.message.c then return end
    local w, text = pending.window, plainText(m.text, 100)
    Log.write(string.format("Server %s click %d after %d ms: %s", m.ok == true and "accepted" or "refused", m.c, (now() - pending.first) * 1000, text))
    counts[m.ok == true and "accepted" or "refused"] = counts[m.ok == true and "accepted" or "refused"] + 1
    if pending.job then
      if m.ok ~= true and job == pending.job then job.why[pending.message.row] = text end
      pending = nil
      return redraw(w)
    end
    pending, w.note = nil, text
    -- The wheel closes after something was done, so that the pilot sees outside
    if m.ok == true and w.screen and w.screen.wheel and not w.toGroup and Windows.open() == w.screen then
      w.closeAt, w.again = now() + 1.5, { page = w.page, at = now() }
    end
    redraw(w)
  end

  function Player.receive(sender, text)
    if not active then return end                -- still loading. The server keeps asking
    if sender ~= Link.serverId() then return Log.once("Ignored a message that did not come from the server") end
    if type(text) ~= "string" or #text > 200000 then return end
    local ok, message = pcall(net.json2lua, text)
    if not ok or type(message) ~= "table" then return Log.once("Ignored a message that could not be read") end
    if receive[message.k] then receive[message.k](message) end
  end

  ---------------------------------------------------------------------------
  function Player.start()
    active = false
    offered, order, server, pending, clickNumber, job = {}, {}, nil, nil, 0, nil
    Ctld.newMission()
    counts = { opened = 0, clicks = 0, accepted = 0, refused = 0, unanswered = 0, updates = 0 }
    active = Windows.start()
    if active then
      safely("looking for our Controls section", function()
        local sections = Api.getInputProfiles and Api.getInputProfiles() or {}
        Log.once(sections.CommsUI and "The CommsUI section is in DCS's Controls"
          or "PROBLEM: DCS does not know our Controls section. Is the folder Mods\\Services\\CommsUI installed?")
      end)
    end
    return active
  end

  function Player.frame()
    Windows.frame()
    if job then safely("unloading everything", work) end
    if not pending or now() - pending.at <= ANSWER_TIME then return end
    if pending.tries < TRIES then
      pending.tries, pending.at = pending.tries + 1, now()
      Link.toServer(pending.message)             -- the same number, so it can only count once
    else
      Log.write("No answer from the server to click " .. pending.message.c)
      counts.unanswered = counts.unanswered + 1
      local w, forJob = pending.window, pending.job
      pending, w.note = nil, "No response, try again."
      if forJob and forJob == job then finish("No response from the server, try again.") end
      redraw(w)
    end
  end

  function Player.stop()
    if not active then return end
    active = false                               -- first, so closing sends nothing to a server we have left
    Windows.stop()
    Log.write(string.format("Summary: opened %d, clicks %d, accepted %d, refused %d, unanswered %d, live updates %d",
      counts.opened, counts.clicks, counts.accepted, counts.refused, counts.unanswered, counts.updates))
    Windows.commsSummary()
  end
end
