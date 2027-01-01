![CommsUI: clear, clickable menus for DCS World](docs/pictures/banner.png)

# CommsUI (beta)

**Clear, clickable windows for the DCS radio, tasking and cargo menus.** Works with mouse, keyboard, HOTAS, TrackIR and VR. By MK84, for DCS World.

Talk to ATC, call the ground crew, join tasks and load cargo without digging through nested menus. Each window can be a list or, for most of them, a wheel where you choose by looking. DCS's own radio menu stays available.

**Works with [MOOSE](#moose) and [Foothold](#foothold).** Add one line to your mission for each, and their tasks and cargo appear in CommsUI.

> **Note:** CommsUI is vibe-coded with the help of [Claude](https://claude.ai), Anthropic's AI assistant. MK84 directs the design and tests it in DCS. The code is open, so you can check it yourself before you use it.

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

## Head trackers

The wheels follow where you look in the cockpit, and are made and tested with TrackIR. Tobii is untested, but could work, because it also moves your view in DCS. If you have one, please [tell us how it goes](https://github.com/I-MK84-I/CommsUI/issues). Lists need no head tracker.

## In VR

The windows and wheels can be used in VR. They stay in front of your seat and do not follow your head, because that is where DCS draws its flat windows. VR has had less testing than a monitor so far, so reports are very welcome.

## For mission makers

Load `CommsUI-Mission.lua` in your mission, then connect what you already use. Your scripts stay in charge, and their F10 menus keep working.

| You use | Add this line | Players get |
| --- | --- | --- |
| MOOSE player tasking | `CommsUI.tasks.moose(my_tasks)` | Tasking |
| MOOSE CTLD | `CommsUI.cargo.moose(my_ctld)` | Cargo |
| Foothold's missions | `CommsUI.tasks.foothold()` | Tasking |
| Foothold's CTLD | `CommsUI.cargo.foothold()` | Cargo |
| The standalone CTLD script | `CommsUI.cargo.standalone()` | Cargo |

### MOOSE

[MOOSE](https://github.com/FlightControl-Master/MOOSE) is a scripting framework for DCS missions.

- **Tasking:** players see the tasks of your `PLAYERTASKCONTROLLER`, with status, threat, targets, pilots and distance. They join, leave, and mark the target with a click. You can also limit the pilots on each task. From mission kit 0.6.18, one example file connects all your controllers by itself, so your own scripts need no change.
- **Cargo:** troops, crates, what is nearby and what is on board each have their own tab, with weight and stock. Players load, unload and build there. Tested with MOOSE CTLD 1.3.43 and 1.4.46.

![MOOSE CTLD in the Cargo window](docs/pictures/cargo.png)

### Foothold

Foothold is a series of dynamic campaigns for DCS, first made by Dzsekeb and continued by Lekaa.

- **Tasking:** missions, strikes, transports and joint missions each have their own tab, with targets left and reward. Players sign up so that others can see who is on a mission. This does not change Foothold's own rewards.
- **Cargo:** Foothold's prices and ranks are shown, with the credits of your side.

Load `CommsUI-Mission.lua` and `Examples\Foothold.lua` from the kit after Foothold's own scripts. Do this again for each new Foothold version. Tested with Foothold Syria 6.7.8.1.

![Foothold's missions in the Tasking window](docs/pictures/foothold.png)

### Your own tasks

These need no other script:

```lua
local ops = CommsUI.tasks.board("Kutaisi Ops", { side = "blue" })
ops:add { name = "SA-6 at Senaki", target = "Senaki SA-6" }
```

### Your own windows

A window can show anything your mission knows, with buttons that do something. This one lists the tankers and AWACS of your side, and marks them on the map. It is in the mission kit from version 0.6.18, and you only change the group names:

![A window with support flights](docs/pictures/support.png)

Each window is one table. You say what the rows and buttons are, and CommsUI draws it and handles the mouse and keys:

```lua
local open = false

CommsUI.window {
  id      = "gates",
  title   = "GATES",
  columns = {
    { id = "name",  title = "Gate",  width = 60 },
    { id = "state", title = "State", width = 40 },
  },
  rows    = function(player)
    return { { id = "north", name = "North gate", state = open and "Open" or "Closed" } }
  end,
  buttons = {
    { id = "switch", text = "Open or close", action = function(player, row)
      open = not open
      return open and "The gate is open." or "The gate is closed."
    end },
  },
}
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

CommsUI is a community project. It is not made or endorsed by Eagle Dynamics, Anthropic, or the makers of MOOSE, CTLD or Foothold. None of their code is in CommsUI.
