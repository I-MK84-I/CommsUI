-- MOOSE player tasking in the Tasking window. Load in this order: Moose_.lua, CommsUI-Mission.lua, this file.
-- "Convoy" is the name of an enemy group in the Mission Editor.

local my = PLAYERTASKCONTROLLER:New("Kobuleti", coalition.side.BLUE, PLAYERTASKCONTROLLER.Type.A2G)
my:SetMenuName("Kobuleti")

local task = PLAYERTASK:NewFromTarget(GROUP:FindByName("Convoy"), true, 5)
task:SetMenuName("Convoy")
task:AddFreetext("Destroy the trucks before they reach Senaki.")
my:AddPlayerTaskToQueue(task)

CommsUI.tasks.moose(my, { limit = 4 })          -- this line connects it. At most 4 pilots on each task
