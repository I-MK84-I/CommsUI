COMMSUI SERVER @VERSION@
Not for players. For dedicated servers only. By MK84.
https://github.com/I-MK84-I/CommsUI

Players, and anyone who hosts from their own PC, need the zip CommsUI-@VERSION@ instead.

A server only needs CommsUI for windows made for a mission, such as Tasking and Cargo. The F10, Radio, Ground Crew
and CTLD windows work without it.


INSTALL
1. Stop the server.
2. Copy the folder "Scripts" into the server's folder in Saved Games. With more than one server, do this for each.
3. Allow CommsUI to reach the mission. Open Config\autoexec.cfg in the same folder with Notepad, or make it.
   Add these lines. If net.allow_unsafe_api is already there, only add the missing words to it.

     if not net then net = {} end
     net.allow_unsafe_api = { "userhooks" }
     net.allow_dostring_in = { "mission", "scripting" }

   This lets every script in the server's Scripts\Hooks folder run code in missions, so only keep scripts
   there that you trust.
4. Start the server. When the first mission starts, it makes the file Config\CommsUI-server.lua in
   the same folder in Saved Games. That file is not in the zip, so an update never replaces your settings. In it
   you choose what happens to players:

     playersWithoutMod       players without CommsUI                   "kick" is standard
     playersWithOldVersion   players with an older CommsUI than the    "warn" is standard
                             server's, or one that does not match

   Both can be "nothing", "warn" or "kick", and only count in missions that use CommsUI. Fill in "download" as well,
   so that players know where to get it.

     commsKeyOpensCommsUI    true: a player's own comms key opens the Radio window of CommsUI, in missions that use
                             CommsUI. Pressed again within 2 seconds, it opens DCS's own menu. false is standard

   A change counts from the next mission start. The comms key needs version 0.6.17 or newer on the player's side.


UPDATE
Stop the server, copy the folder "Scripts" again, and start the server. Your settings stay as they are.
Players with an older version than the server are then warned, so give them the new version first.
If you used the full zip before, you can delete the folder Mods\Services\CommsUI on the server. It does no harm.


WHEN SOMETHING GOES WRONG
Look in Logs\CommsUI.log on the server. Lines with PROBLEM say what to do. The log of the time before is
CommsUI.log.old.

If that does not help, open an issue at https://github.com/I-MK84-I/CommsUI/issues and attach CommsUI.log of the
server, and that of a player if you can. Tell us the mission, the aircraft, what was done, and what happened.

For questions, you can also send a message to MK84 on Discord, on the official DCS server "DCS by Eagle Dynamics".


REMOVING COMMSUI
Delete Scripts\Hooks\CommsUI.lua and the files in Config whose names start with CommsUI.


Open source under the Apache License 2.0. The licence covers the code, not the name: please give a changed version
its own name. See LICENSE.txt, NOTICE.txt and NAME-POLICY.txt.

CommsUI is a community project. It is not made or endorsed by Eagle Dynamics.
