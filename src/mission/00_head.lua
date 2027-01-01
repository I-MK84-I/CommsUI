if not (env and trigger and timer) then error("[CommsUI] CommsUI-Mission.lua belongs in a mission (DO SCRIPT FILE), not in Scripts\\Hooks. Please delete it here", 0) end
if CommsUI then error("[CommsUI] CommsUI-Mission.lua is loaded twice in this mission. Please load it once", 0) end
CommsUI = { version = "@VERSION@", protocol = @PROTOCOL@ }
local Tools, Threat, Places, Tasks, Cargo = {}, {}, {}, {}, {}      -- what the parts below share
