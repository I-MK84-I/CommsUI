-- Somebody loaded this file in a mission by mistake
if rawget(_G, "trigger") and rawget(_G, "timer") and rawget(_G, "world") then
  error("[CommsUI] This is the mod's own file. In a mission, load CommsUI-Mission.lua from the mission kit instead", 0)
end

-- Settings, log and small helpers used by every other part.
local VERSION  = "@VERSION@"
local PROTOCOL = @PROTOCOL@                -- goes up when player, server and mission files must match again
local CHANNEL  = "CommsUI"          -- our message name inside DCS's own message system

local Api = Sim or DCS
local Log, Files, Link, Look, Display, Keys, Capture, Menu = {}, {}, {}, {}, {}, {}, {}, {}
local Windows, Radios, MenuWindow, Ctld, Player, Mission, Server, Wheel = {}, {}, {}, {}, {}, {}, {}, {}

local function now() return Api.getRealTime() end
local function plainText(value, most) return (tostring(value == nil and "" or value):gsub("%c", " "):sub(1, most)) end
local function asTable(value) return type(value) == "table" and value or {} end

do
  local path = lfs.writedir() .. "Logs\\CommsUI.log"
  pcall(function() os.remove(path .. ".old"); os.rename(path, path .. ".old") end)      -- keep the log of the previous time
  local file = io.open(path, "w")
  local seen = {}

  function Log.write(text)
    if file then file:write(os.date("%H:%M:%S") .. "  " .. text .. "\n"); file:flush() end
  end
  -- For lines that would otherwise come back many times in one mission
  function Log.once(text)
    if not seen[text] then seen[text] = true; Log.write(text) end
  end
  function Log.newMission() seen = {} end
end

-- Runs something without ever letting an error reach DCS or other mods
local function safely(label, fn, ...)
  local ok, result = pcall(fn, ...)
  if not ok then Log.once("ERROR in " .. label .. ": " .. tostring(result)); return nil, false end
  return result, true
end

-- Reads a settings file. It holds only values, so it gets no functions to use.
function Files.load(path)
  local chunk = loadfile(path)
  if not chunk then return nil end
  setfenv(chunk, {})
  local ok, result = pcall(chunk)
  return ok and type(result) == "table" and result or nil
end

function Files.save(path, text)
  local file = io.open(path, "w")
  if not file then return false end
  file:write(text)
  file:close()
  return true
end
