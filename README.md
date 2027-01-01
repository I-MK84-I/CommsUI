![CommsUI: DCS menus you choose by looking](docs/pictures/banner.png)

# CommsUI (beta)

**Clear, clickable windows for the DCS radio, tasking and cargo menus.** Works with mouse, keyboard, HOTAS, TrackIR and VR. By MK84, for DCS World.

Talk to ATC, call the ground crew, join tasks and load cargo without digging through nested menus. Each window can be a list or, for most of them, a wheel where you choose by looking. DCS's own radio menu stays available.

**[Download the latest release](https://github.com/I-MK84-I/CommsUI/releases)**

| You are | Take |
| --- | --- |
| A player, or you host from your own PC | `CommsUI-x.x.x.zip` |
| Running a dedicated server | `CommsUI-Server-x.x.x.zip` |
| Making missions | `CommsUI-mission-kit-x.x.x.zip` |

"Source code (zip)" is not the mod. You cannot install that one.

## Install

1. Close DCS.
2. Copy the folders `Scripts` and `Mods` from the zip into `Saved Games\DCS`.
3. Start DCS, take a slot, and press **Left Ctrl + Left Shift + X** for the list of windows.

To update, do the same again. Servers have their own steps in the README of their zip.

## Keys

| Keys | Window | Works on |
| --- | --- | --- |
| LCtrl + LShift + X | List of all windows | any server |
| LCtrl + LShift + LAlt + R | Radio, with your radios on top | any server |
| LCtrl + LShift + LAlt + G | Ground crew | any server |
| LCtrl + LShift + LAlt + F | F10 menu | any server |
| LCtrl + LShift + LAlt + C | CTLD | servers with CTLD |
| LCtrl + LShift + LAlt + V | Tasking | missions that use CommsUI |
| LCtrl + LShift + LAlt + C | Cargo, in place of CTLD | missions that use CommsUI |

Inside a window, use whichever you like:

- **F1 to F12**, as in the DCS radio menu
- **the mouse**
- **your own DCS keys for Next, Previous, Select and Return.** If you already use them for the radio menu, on the keyboard or your HOTAS, they work here too. They have no keys until you set them, in Options, Controls, "Command menu".

Change the keys that open the windows in Options, Controls, "CommsUI". If a server makes your comms key open CommsUI, press it twice for DCS's own menu.

![The Tasking window](docs/pictures/task.png)

## In VR

The windows and wheels can be used in VR. They stay in front of your seat and do not follow your head, because that is where DCS draws its flat windows. VR has had less testing than a monitor so far, so reports are very welcome.

## For mission makers

Tasking and Cargo connect to these with one line each:

- MOOSE player tasking and MOOSE CTLD
- the standalone CTLD script
- Foothold

You can also make your own tasks without MOOSE, or your own windows:

```lua
local ops = CommsUI.tasks.board("Kutaisi Ops", { side = "blue" })
ops:add { name = "SA-6 at Senaki", target = "Senaki SA-6" }
```

The mission kit has a step by step tutorial, a complete guide, and demo missions. You can also read the [guide](docs/Guide.md) here.

Missions only send descriptions of windows, never code. The server checks every click.

## Report a problem

CommsUI is a beta, so reports help a lot. [Open an issue](https://github.com/I-MK84-I/CommsUI/issues) with your aircraft, the server or mission, what you did and what happened. Attach `Saved Games\DCS\Logs\CommsUI.log`.

For questions, you can also message **MK84** on the official DCS Discord, "DCS by Eagle Dynamics".

## Build it yourself

The program is in `src`, split into parts. `build.py` joins them and makes the zips in `out`. It needs Python 3 and two packages:

```
pip install markdown pydcs
python build.py
```

## Licence and name

Open source under the [Apache License 2.0](LICENSE). The licence covers the code, not the name, so please give a changed version its own name. See the [name policy](NAME-POLICY.md).

CommsUI is a community project. It is not made or endorsed by Eagle Dynamics.
