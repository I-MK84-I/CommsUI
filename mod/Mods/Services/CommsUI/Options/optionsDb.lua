-- The choices on CommsUI's page in DCS's Options, Special. DCS saves them, and CommsUI only reads them.
local DbOption = require("Options.DbOption")
local Item, Range = DbOption.Item, DbOption.Range

local function style() return DbOption.new():setValue(0):combo({ Item("List"):Value(0), Item("Wheel"):Value(1) }):enabledSim() end

return {
  radioStyle = style(),
  crewStyle  = style(),
  f10Style   = style(),
  ctldStyle  = style(),
  cargoStyle = style(),
  deadZone   = DbOption.new():setValue(8):slider(Range(4, 20)):enabledSim(),
  wheelSize  = DbOption.new():setValue(2):combo({ Item("Small"):Value(1), Item("Medium"):Value(2), Item("Large"):Value(3) }):enabledSim(),
}
