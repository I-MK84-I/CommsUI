--## board
-- My first CommsUI mission
local ops = CommsUI.tasks.board("Kobuleti Strike", { side = "blue" })
--## task1
ops:add { name = "Destroy the supply trucks", target = "Supply trucks" }
--## task2
ops:add {
  name    = "Destroy the supply trucks",
  target  = "Supply trucks",
  details = "Four trucks bring fuel to the front. Stop them.",
  actions = { "mark", "smoke", {
    name   = "Blow up one truck (only for testing)",
    button = "Blow up",
    run    = function(player, task)
      local group = Group.getByName("Supply trucks")
      local truck = group and group:getUnit(1)
      if not truck then return false, "No trucks are left." end
      trigger.action.explosion(truck:getPoint(), 100)
      return "One truck is hit."
    end,
  } },
}
--## task3
ops:add {
  name    = "Destroy the supply trucks",
  target  = "Supply trucks",
  details = "Four trucks bring fuel to the front. Stop them.",
  limit   = 4,
  actions = { "mark", "smoke" },
  onEnd   = function(result, pilots, task)
    trigger.action.outText("The supply trucks: " .. result, 15)
  end,
}
--## request
ops:request {
  name    = "Request a tank hunt",
  spawn   = "Reserve tanks",
  zone    = "Tank valley",
  details = "Enemy tanks appear in Tank valley, and you are put on the task.",
}
--## window
local places = {
  { id = "valley", name = "Tank valley",    zone = "Tank valley",    ends = 0 },
  { id = "range",  name = "Training range", zone = "Training range", ends = 0 },
}

CommsUI.window {
  id      = "smoke",
  title   = "SMOKE",
  refresh = 5,
  columns = {
    { id = "name",  title = "Place", width = 60 },
    { id = "state", title = "Smoke", width = 40, middle = true, colours = { Burning = "warning" } },
  },

  rows = function(player)
    local rows = {}
    for i, place in ipairs(places) do
      rows[i] = { id = place.id, place = place, name = place.name, state = timer.getTime() < place.ends and "Burning" or "None" }
    end
    return rows
  end,

  buttons = {
    { id = "smoke", text = "Smoke",
      check = function(player, row)
        if timer.getTime() < row.place.ends then return false, "There is smoke already." end
        return true
      end,
      action = function(player, row)
        local at = trigger.misc.getZone(row.place.zone).point
        trigger.action.smoke({ x = at.x, y = land.getHeight({ x = at.x, y = at.z }), z = at.z }, trigger.smokeColor.Green)
        row.place.ends = timer.getTime() + 300
        return "Green smoke at " .. row.place.name .. "."
      end },
  },
}
