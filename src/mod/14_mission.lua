-- The way from the server hook into the mission and back. What players send reaches the mission as
-- plain hexadecimal digits, so nothing in it can ever run as code.
do
  local route, asking                            -- the way that works here, and the question being asked
  local ways, probe, lastProbe, failed = {}, nil, -100, 0
  local slowest = 0
  Mission.FIELD, Mission.RECORD = "\31", "\30"

  local function inMission(code) return "a_do_script(" .. string.format("%q", code) .. ")" end
  local function hex(text) return (text:gsub(".", function(c) return string.format("%02x", c:byte()) end)) end
  local function unhex(text) return (text:gsub("%x%x", function(pair) return string.char(tonumber(pair, 16)) end)) end
  local function answerIn(...)
    for i = 1, select("#", ...) do
      local value = select(i, ...)
      if type(value) == "string" and value:sub(1, 3) == "CUI" then return value end
    end
  end

  -- Way 1 and 2: DCS hands the mission's answer straight back. Not every DCS version does.
  local handed
  ways[1] = { name = "a_do_script", ask = function(code)
    local call = rawget(_G, "a_do_script")
    handed = type(call) == "function" and answerIn(select(2, pcall(call, code))) or nil
  end, collect = function() local answer = handed; handed = nil; return answer end }
  ways[2] = { name = "direct answer", ask = function(code)
    handed = net.dostring_in and answerIn(select(2, pcall(net.dostring_in, "mission", "return " .. inMission(code)))) or nil
  end, collect = ways[1].collect }

  -- Way 3 and 4: the mission writes its answer into mission flags as numbers, and we read the flags.
  -- Three letters fit in one flag. If DCS cannot keep such large numbers, one letter is used.
  local function flagWay(perFlag)
    local turn = 0
    return { name = "mission flags, " .. perFlag .. " per flag", ask = function(code)
      if not net.dostring_in then return end
      turn = turn % 9999 + 1
      pcall(net.dostring_in, "mission", inMission("local r = tostring((function() " .. code .. " end)()) local each, n = " .. perFlag .. [[, 0
        local set = trigger.action.setUserFlag
        for i = 1, #r, each do
          local v = 0
          for k = 0, each - 1 do v = v * 256 + (r:byte(i + k) or 0) end
          n = n + 1
          set("CommsUI" .. n, v)
        end
        set("CommsUILength", #r)
        set("CommsUITurn", ]] .. perFlag * 10000 + turn .. ")"))
    end, collect = function()
      if not net.dostring_in then return end
      local ok, first, second = pcall(net.dostring_in, "scripting", "local each, turn = " .. perFlag .. ", " .. perFlag * 10000 + turn .. [[
        local get = trigger.misc.getUserFlag
        if get("CommsUITurn") ~= turn then return "" end
        local length, parts = get("CommsUILength"), {}
        for i = 1, math.ceil(length / each) do parts[i] = string.format("%0" .. each * 2 .. "x", get("CommsUI" .. i)) end
        return "CUIHEX" .. string.format("%08d", length) .. table.concat(parts)]])
      local text = ok and answerIn(first, second)
      if text and text:sub(1, 6) == "CUIHEX" then return unhex(text:sub(15)):sub(1, tonumber(text:sub(7, 14))) end
    end }
  end
  ways[3], ways[4] = flagWay(3), flagWay(1)

  -- Tries each way with every kind of character, one step a frame, until one brings the answer back whole
  local everyCharacter = {}
  for i = 0, 255 do everyCharacter[i + 1] = string.char(i) end
  everyCharacter = "CUIT" .. table.concat(everyCharacter)

  function Mission.find()
    if route then return true end
    if not probe then
      if now() - lastProbe < 3 then return false end
      probe = { way = 1 }
    end
    local way = ways[probe.way]
    if not way then
      probe, lastProbe, failed = nil, now(), failed + 1
      if failed == 3 then
        Log.write("PROBLEM: DCS does not let CommsUI reach the mission. " .. (net.dostring_in and "" or "net.dostring_in is switched off. ")
          .. "Add the lines from README.txt to Config\\autoexec.cfg and restart DCS")
      end
      return false
    end
    if not probe.at then
      probe.at = now()
      way.ask('local t = {} for i = 0, 255 do t[i + 1] = string.char(i) end return "CUIT" .. table.concat(t)')
    end
    local answer = way.collect()
    if answer == everyCharacter then
      Log.write("Reached the mission by way of: " .. way.name)
      route, probe = way, nil
      return true
    elseif answer or probe.way <= 2 or now() - probe.at > 1 then probe.way, probe.at = probe.way + 1, nil end
    return false
  end
  function Mission.unreachable() return failed >= 3 and not route end

  -- One question at a time. The answer may come in the same frame or a later one.
  function Mission.busy()
    if not asking then return false end
    local answer = route.collect()
    if answer then
      local done, took = asking.done, (os.clock() - asking.started) * 1000
      asking = nil
      if took > slowest + 1 then slowest = took; Log.write(string.format("Longest visit to the mission so far: %.1f ms", took)) end
      done(answer)
    elseif now() - asking.at > 2 then
      asking = nil
      Log.once("ERROR: the mission did not answer in time")
    end
    return asking ~= nil
  end

  local function ask(code, done)
    asking = { at = now(), started = os.clock(), done = done }
    route.ask(code)
    Mission.busy()                               -- usually answered at once
  end
  function Mission.who(done) ask('return CommsUI and CommsUI.identify and CommsUI.identify() or "CUI0"', done) end
  function Mission.pass(records, done)
    ask('return CommsUI.bridge("' .. hex(table.concat(records, Mission.RECORD)) .. '")', done)
  end

  function Mission.reset() route, asking, probe, lastProbe, failed = nil, nil, nil, -100, 0 end
end
