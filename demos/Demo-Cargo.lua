--[[
  Demo-Cargo.lua - your own cargo in the Cargo window, without any CTLD script, and a supply task for it.
  Load CommsUI-Mission.lua first, then this file. You may copy anything from here.

  Take a helicopter. Players open the window with LCtrl+LShift+LAlt+C.
  Load medical supplies in the trigger zone "supply" and bring them to the zone "outpost" (green smoke).
]]
local WEIGHT = 300                              -- kg for one box
local aboard, left = {}, 5                      -- aboard[unit name] = number of boxes

local function inside(unit, zoneName)
  local zone, at = trigger.misc.getZone(zoneName), unit:getPoint()
  return (at.x - zone.point.x) ^ 2 + (at.z - zone.point.z) ^ 2 <= zone.radius ^ 2
end
local function setBoxes(unit, number)
  aboard[unit:getName()] = number
  trigger.action.setUnitInternalCargo(unit:getName(), number * WEIGHT)      -- leave this out beside a CTLD script, which sets the weight itself
end

CommsUI.cargo.add {
  name = "Hospital",
  side = coalition.side.BLUE,

  -- What the player can get here
  available = function(player)
    return { { id = "medical", name = "Medical supplies", weight = WEIGHT, amount = left .. " left", note = "bring these to the outpost" } }
  end,

  -- What the aircraft carries
  onBoard = function(player)
    local boxes = aboard[player.unit:getName()] or 0
    if boxes == 0 then return {} end
    return { { id = "medical", name = "Medical supplies", weight = boxes * WEIGHT, amount = boxes, count = boxes } }
  end,

  -- May the player do this now? Used to grey out the button, and checked again when it is pressed
  check = function(player, action)
    if player.unit:getDesc().category ~= Unit.Category.HELICOPTER then return false, "Only helicopters can carry this." end
    if player.unit:inAir() then return false, "Land first." end
    if action == "load" and left == 0 then return false, "No supplies left." end
    if action == "load" and not inside(player.unit, "supply") then return false, "Go to the supply zone first." end
    return true
  end,

  load = function(player)
    left = left - 1
    setBoxes(player.unit, (aboard[player.unit:getName()] or 0) + 1)
    return true, "Medical supplies are on board."
  end,

  unload = function(player)
    setBoxes(player.unit, 0)
    return true, "The supplies are out."
  end,
}

-- A new aircraft starts empty
local watcher = {}
function watcher:onEvent(event)
  if event.id == world.event.S_EVENT_BIRTH and event.initiator and event.initiator.getName then aboard[event.initiator:getName()] = nil end
end
world.addEventHandler(watcher)

-- A supply task. It ends by itself when two boxes have been unloaded at the outpost
local ops = CommsUI.tasks.board("Kobuleti Supply", { side = "blue" })
ops:add { name = "Medical supplies for the outpost", deliver = { ["Medical supplies"] = 2 }, to = "outpost", actions = { "mark" } }

-- Green smoke at the outpost, renewed every five minutes
timer.scheduleFunction(function(_, time)
  local at = trigger.misc.getZone("outpost").point
  trigger.action.smoke({ x = at.x, y = land.getHeight({ x = at.x, y = at.z }), z = at.z }, trigger.smokeColor.Green)
  return time + 300
end, nil, timer.getTime() + 5)
