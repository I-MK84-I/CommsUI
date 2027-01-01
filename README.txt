COMMSUI @VERSION@
Mission windows that work alongside the DCS radio menu. By MK84.
https://github.com/I-MK84-I/CommsUI

This is an early version.


INSTALL
1. Close DCS.
2. Copy the folders "Scripts" and "Mods" into Saved Games\DCS. Your folder may have a slightly different
   name, such as DCS.openbeta.
3. Start DCS, take a slot, and press Left Ctrl + Left Shift + X for the list of windows.

UPDATE
Close DCS and copy both folders again. Let Windows replace the files. Your keys and settings stay as they are.


KEYS
     LCtrl + LShift + X              List of all windows

On any server, also without CommsUI on the server:

     LCtrl + LShift + LAlt + R       Radio          DCS's radio menu, with your radios on top
     LCtrl + LShift + LAlt + G       Ground crew    rearm, refuel, ground power and so on
     LCtrl + LShift + LAlt + F       F10 menu       the server's own menu items
     LCtrl + LShift + LAlt + C       CTLD           loading and building with CTLD, if the server has it

Only if the server and the mission use CommsUI, and the mission offers them:

     LCtrl + LShift + LAlt + V       Tasking        tasks to join
     LCtrl + LShift + LAlt + C       Cargo          opens instead of CTLD
     no key until you set one        Unload everything

- Inside a window, use the keys of your DCS radio menu, normally F1 to F12, or the mouse.
- To change keys, or to use buttons on your stick or throttle: Options, Controls, then choose "CommsUI" in the
  aircraft list.
- DCS's own radio menu still works. If your own comms key opens CommsUI instead, the server has chosen that.
  Press the key twice for DCS's own menu.
- "Unload everything" puts down all that is on board, without opening a window. It is made for a hover. A short
  text at the top of the screen tells what was unloaded, or why not.


WHEELS
Radio, Ground crew, F10, CTLD and Cargo can be a wheel instead of a list. Wheels are made for TrackIR.
Choose it for each window: Options, Special, CommsUI.

1. Press the window's key to open the wheel.
2. Look at an item.
3. Press the same key again to choose it.

To go back or close, look at the middle and press the key. To use another radio, look at the radios above the
wheel. F1 to F12 work too. A grey item cannot be chosen now.

In a hover, moving your head can also move your hands on the controls. The list may then be better for CTLD
and Cargo.


REPORT A PROBLEM
1. Look in Saved Games\DCS\Logs\CommsUI.log. Lines with PROBLEM say what to do.
2. If that does not help, go to https://github.com/I-MK84-I/CommsUI/issues and see if it is already there.
3. If not, open a new issue. Tell us your aircraft, the server or mission, what you did, and what happened.
   Attach CommsUI.log. If DCS was started again since then, attach CommsUI.log.old instead.

For questions, you can also send a message to MK84 on Discord. Find me on the official DCS server, "DCS by Eagle
Dynamics". Please report problems on GitHub, so that others can see them too.

The log has no passwords. You can open it with Notepad to see what is in it.


SINGLE PLAYER, AND HOSTING FROM YOUR OWN PC
Tasking, Cargo and other windows made for a mission need one more step, once:

1. Close DCS.
2. Open Config\autoexec.cfg in the same folder in Saved Games with Notepad, or make it. Add these lines. If
   net.allow_unsafe_api is already there, only add the missing words to it.

     if not net then net = {} end
     net.allow_unsafe_api = { "userhooks" }
     net.allow_dostring_in = { "mission", "scripting" }

   This lets every script in your Scripts\Hooks folder run code in missions, so only keep scripts there that
   you trust.
3. Start DCS.


SERVERS AND MISSION MAKERS
Dedicated servers use the zip CommsUI-Server instead. It has its own README.
Mission makers use the mission kit. Start with Tutorial.html. Guide.html explains everything else.


REMOVE COMMSUI
Delete Scripts\Hooks\CommsUI.lua, Mods\Services\CommsUI, and the files in Config whose names start with CommsUI.


LICENCE AND NAME
Open source under the Apache License 2.0. You may use, change and share it, and the licence has the conditions.
It covers the code, not the name: please give a changed version its own name. It may say "based on CommsUI by
MK84". See LICENSE.txt, NOTICE.txt and NAME-POLICY.txt.

CommsUI is a community project. It is not made or endorsed by Eagle Dynamics.
