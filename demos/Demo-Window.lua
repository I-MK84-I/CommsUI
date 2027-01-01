--[[
  Demo-Window.lua - the smallest useful example of a CommsUI window.
  Load CommsUI-Mission.lua first, then this file. You may copy anything from here.

  Players open it with "Open the list of windows" (LCtrl+LShift+X).
  "player" is always a table with id, name and side.
]]

local lamps = {
  { id = "tower",  name = "Tower lamp",  on = false, times = 0 },
  { id = "hangar", name = "Hangar lamp", on = true,  times = 0 },
  { id = "runway", name = "Runway lamp", on = false, times = 0 },
}

CommsUI.window {
  id      = "lamps",
  title   = "LAMPS",
  columns = {
    { id = "name",  title = "Lamp",         width = 50 },
    { id = "state", title = "State",        width = 20, middle = true, colours = { On = "good", Off = "muted" } },
    { id = "times", title = "Times changed", width = 25, middle = true },
  },

  -- What this player sees now. Every row needs its own id
  rows = function(player)
    local rows = {}
    for i, lamp in ipairs(lamps) do
      rows[i] = { id = lamp.id, lamp = lamp, name = lamp.name, state = lamp.on and "On" or "Off", times = lamp.times,
        details = { "Last changed by " .. (lamp.by or "nobody") .. "." } }
    end
    return rows
  end,

  buttons = {
    { id = "switch",
      text   = function(player, row) return row.lamp.on and "Switch off" or "Switch on" end,
      -- Says whether the button may be used. It also runs again on the server when the button is pressed
      check  = function(player, row)
        if row.lamp.broken then return false, "This lamp is broken. Repair it first." end
        return true
      end,
      action = function(player, row)
        local lamp = row.lamp
        lamp.on, lamp.times, lamp.by = not lamp.on, lamp.times + 1, player.name
        return lamp.name .. (lamp.on and " is on." or " is off.")
      end },

    { id = "break",
      text    = function(player, row) return row.lamp.broken and "Repair" or "Break" end,
      -- Asks "are you sure?" first. Without a question the button works at once
      confirm = function(player, row) return not row.lamp.broken and "Really break the " .. row.lamp.name:lower() .. "?" or nil end,
      action  = function(player, row)
        local lamp = row.lamp
        lamp.broken, lamp.on, lamp.by = not lamp.broken, false, player.name
        return lamp.name .. (lamp.broken and " is broken." or " is repaired.")
      end },
  },
}

-- A second window, so the list of windows has something to choose from. It has tabs, a status line, and
-- many rows. It changes by itself every five seconds.
CommsUI.window {
  id      = "airfield",
  title   = "AIRFIELD",
  pages   = { "Blue", "Red" },
  refresh = 5,
  status  = function(player) return "Mission time: " .. math.floor(timer.getTime()) .. " seconds" end,
  columns = { { id = "name", title = "Airfield", width = 60 }, { id = "distance", title = "Distance", width = 30, middle = true } },
  rows = function(player)
    local rows, unit = {}, CommsUI.unit(player)
    for page, side in ipairs({ coalition.side.BLUE, coalition.side.RED }) do
      for _, base in ipairs(coalition.getAirbases(side)) do
        local distance = "-"
        if unit then
          local a, b = unit:getPoint(), base:getPoint()
          distance = string.format("%d km", math.sqrt((a.x - b.x) ^ 2 + (a.z - b.z) ^ 2) / 1000)
        end
        rows[#rows + 1] = { id = base:getName(), page = page, name = base:getName(), distance = distance }
      end
    end
    return rows
  end,
}
