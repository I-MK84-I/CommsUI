-- MOOSE CTLD in the Cargo window. Load in this order: Moose_.lua, CommsUI-Mission.lua, this file.
-- "Template Squad" and "Template Humvee" are groups of your own side with "Late activation". "supply" is a trigger zone.
-- Only groups with "CH-47" in their name can use this CTLD.

local my = CTLD:New(coalition.side.BLUE, { "CH-47" }, "Blue Cargo")
my:AddTroopsCargo("Rifle Squad", { "Template Squad" }, CTLD_CARGO.Enum.TROOPS, 8, 90)
my:AddCratesCargo("Humvee", { "Template Humvee" }, CTLD_CARGO.Enum.VEHICLE, 1, 2500)
my:AddCTLDZone("supply", CTLD.CargoZoneType.LOAD, SMOKECOLOR.Blue, true, false)
my:__Start(3)

CommsUI.cargo.moose(my)                         -- this line connects it
