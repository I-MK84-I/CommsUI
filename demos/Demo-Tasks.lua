--[[
  Demo-Tasks.lua - your own tasks in the Tasking window, without MOOSE.
  Load CommsUI-Mission.lua first, then this file. You may copy anything from here.

  Players open it with LCtrl+LShift+LAlt+V.
]]

local ops = CommsUI.tasks.board("Kobuleti Ops", { side = "blue", tab = "Tasks" })

-- 1. The simplest task: a name and a target. "Depot" is the name of an enemy group in the Mission Editor.
--    CommsUI works out the place, the distance and the threat, and ends the task when the group is destroyed
ops:add { name = "Destroy the depot trucks", target = "Depot" }

-- 2. With a briefing, room for two pilots, and the ready-made buttons
ops:add {
  name    = "SA-8 site near Senaki",
  target  = "Air Defence",
  details = "Two SA-8 launchers protect Senaki airfield. Destroy both.",
  limit   = 2,
  actions = { "mark", "smoke", "flare" },
}

-- 3. A button of your own. This one is only for the demo: it blows up a truck, so you can see a task end without weapons
ops:add {
  name    = "Truck convoy (try this first)",
  target  = "Convoy",
  details = "Join, go to My Task and press Blow up until no truck is left. The task then ends by itself as Success.",
  actions = { {
    name = "Blow up one truck", button = "Blow up",
    run  = function(player, task)
      local group = Group.getByName("Convoy")
      local truck = group and group:getUnit(1)
      if not truck then return false, "No trucks are left." end
      trigger.action.explosion(truck:getPoint(), 100)
      return "One truck is hit."
    end,
  } },
}

-- 4. Nothing to destroy: your script decides. The target is a trigger zone, and only helicopters can join
local medevac = ops:add { name = "Medical flight to Kutaisi", target = "Kutaisi area", aircraft = "helicopter", threat = false, details = "Fly to Kutaisi. The task ends when you are over the airfield." }
timer.scheduleFunction(function(_, time)
  if not medevac:isOpen() then return nil end           -- it has ended, so stop looking
  local place = medevac:place()
  for _, pilot in ipairs(medevac:pilots()) do
    local at = pilot.unit and pilot.unit:getPoint()
    if at and (at.x - place.x) ^ 2 + (at.z - place.z) ^ 2 < 3000 ^ 2 then medevac:success("The patients have arrived.") end
  end
  return time + 5
end, nil, timer.getTime() + 5)

-- 5. A button that makes a new task when a player asks for one. "Tanks" and "Trucks" are groups with "Late activation",
--    and a copy of one of them appears at a free spot in one of the trigger zones
ops:request {
  name    = "Request close air support",
  tab     = "Requests",
  spawn   = { "Tanks", "Trucks" },
  zone    = { "Senaki South", "Poti East" },
  details = "Enemy vehicles appear, and you are put on the task.",
}
