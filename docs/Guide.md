# CommsUI guide for mission makers

Version 0.6.17, by MK84. CommsUI gives players windows that work alongside the DCS radio menu, with the mouse, the keyboard or a HOTAS.

You need a little practice with the Mission Editor. To make your own windows you also need some Lua. For everything else, you copy an example and change the names.

**New to scripts in missions?** Start with the [step-by-step tutorial](Tutorial.html). It builds a complete small mission from an empty map. This guide is for looking things up afterwards.

**Contents**

1. [Your first window](#1-your-first-window)
2. [Tasking](#2-tasking): [your own tasks](#your-own-tasks), [requests](#requests), [MOOSE](#moose-player-tasking), [Foothold](#foothold)
3. [Cargo](#3-cargo): [MOOSE CTLD](#moose-ctld), [standalone CTLD](#standalone-ctld), [your own cargo](#your-own-cargo), [supply tasks](#supply-tasks)
4. [Make your own window](#4-make-your-own-window)
5. [Checks, so players cannot cheat](#5-checks-so-players-cannot-cheat)
6. [When something goes wrong](#6-when-something-goes-wrong)
7. [All commands and settings](#7-all-commands-and-settings)

## 1. Your first window

This takes about ten minutes. At the end you have a window with one button in your own mission.

**Prepare your PC (once)**

1. Install the CommsUI mod, as `README.txt` in the mod's zip says.
2. To test missions on your own PC, also do the steps under "Single player and hosting from your own PC" in that file. They add a few lines to `Config\autoexec.cfg`. Without them, DCS does not let CommsUI reach the mission.
3. Restart DCS.

**Make the script**

Open Notepad, paste this, and save it as `MyWindow.lua`. In the Save window, choose "All files" as the type.

```lua
local count = 0

CommsUI.window {
  id      = "counter",
  title   = "MY FIRST WINDOW",
  columns = {
    { id = "name",  title = "Name",  width = 60 },
    { id = "count", title = "Count", width = 40 },
  },
  rows = function(player)
    return { { id = "one", name = "Hello " .. player.name, count = count } }
  end,
  buttons = {
    { id = "add", text = "Add one", action = function(player, row)
      count = count + 1
      return "Counted."
    end },
  },
}
```

**Put it in a mission**

1. Make a mission in the Mission Editor with at least one aircraft for you. For multiplayer, its skill is Client.
2. Open **Triggers** and make a new trigger of the type **MISSION START**.
3. Under Actions, add **DO SCRIPT FILE** and choose `CommsUI-Mission.lua` from this kit.
4. Add a second **DO SCRIPT FILE** below it and choose `MyWindow.lua`.
5. Save the mission and fly it.
6. Press **Left Ctrl + Left Shift + X** and open MY FIRST WINDOW.

**Two files, two jobs**

- `CommsUI.lua` in `Scripts\Hooks` is the mod. Every player installs it with the zip `CommsUI`, and a dedicated server with the zip `CommsUI-Server`.
- `CommsUI-Mission.lua` from this kit goes in the mission. Only you need it, and players get it with the mission.

**Two rules to remember**

- `CommsUI-Mission.lua` always comes before your own script.
- The mission keeps a copy of each file. After you change a script, choose the file again in the Mission Editor and save the mission.

The three missions in the `Demos` folder are ready to fly. Each has its script beside it.

## 2. Tasking

Players open the Tasking window with **Left Ctrl + Left Shift + Left Alt + V**. It looks the same for every kind of tasking. They see the open tasks, join one, and find its buttons under My Task.

### Your own tasks

You do not need MOOSE for this. The complete example is `Demos\Demo-Tasks.lua`.

```lua
local ops = CommsUI.tasks.board("Kutaisi Ops", { side = "blue" })

ops:add { name = "Destroy the SA-6 at Senaki", target = "Senaki SA-6" }
```

`"Senaki SA-6"` is the name of an enemy group in the Mission Editor. That is all. CommsUI works out the position, the distance, the threat and the targets left. When the group is destroyed, the task ends as Success.

The target can be the name of a group, unit, static object or trigger zone, or a list of names. A target that appears later in the mission is waited for.

More settings:

```lua
local ops = CommsUI.tasks.board("Kutaisi Ops", { side = "blue" })

ops:add {
  name     = "Destroy the SA-6 at Senaki",
  target   = "Senaki SA-6",
  details  = "The site protects the airfield. Come in low from the west.",
  limit    = 4,                              -- at most 4 pilots
  time     = 60,                             -- fails after 60 minutes
  aircraft = "airplane",                     -- or "helicopter", or a DCS type name
  actions  = { "mark", "smoke", "flare" },   -- buttons for pilots on the task
  onEnd    = function(result, pilots, task)  -- result is "Success", "Failed" or "Cancelled"
    for _, pilot in ipairs(pilots) do env.info(pilot.name .. ": " .. result) end
  end,
}
```

**Tasks without something to destroy.** Use a trigger zone as the target, and end the task from your own script:

```lua
local ops = CommsUI.tasks.board("Kutaisi Ops", { side = "blue" })
local patrol = ops:add { name = "Patrol the coast", target = "Coast zone" }

-- later in your script:
patrol:success("The coast is clear.")        -- or patrol:fail("...") or patrol:cancel("...")
```

### Requests

A request is a line with a button. When a player presses it, a new task appears and the player is put on it.

1. Make one or more enemy ground groups in the Mission Editor and tick **Late activation**. They never appear themselves.
2. Make one or more round trigger zones on open ground. Players see the zone's name, so give it a clear one.
3. Name both:

```lua
local ops = CommsUI.tasks.board("Kutaisi Ops", { side = "blue" })

ops:request {
  name  = "Request close air support",
  spawn = { "Tanks", "Trucks" },
  zone  = { "Senaki South", "Poti East" },
}
```

Each request places a copy of one group at a free spot in one zone, away from trees, buildings and players. Two can be open at the same time, a player can ask again after five minutes, and a task without pilots is cancelled after ten minutes. You can change all of this, see [requests in chapter 7](#a-request).

Your script can also make the task itself:

```lua
local ops = CommsUI.tasks.board("Kutaisi Ops", { side = "blue" })

ops:request {
  name   = "Request a target",
  create = function(player)
    if not Group.getByName("Reserve tanks") then return nil, "There are no targets left." end
    return { name = "Reserve tanks", target = "Reserve tanks" }
  end,
}
```

### MOOSE player tasking

Load MOOSE, then `CommsUI-Mission.lua`, then your own script. After you have made your `PLAYERTASKCONTROLLER`, add one line:

```text
CommsUI.tasks.moose(my)                 -- "my" is your PLAYERTASKCONTROLLER
CommsUI.tasks.moose(my, { limit = 4 })  -- the same, with at most 4 pilots on each task
```

MOOSE stays in charge of the tasks, and its F10 menu keeps working. With more than one controller, use one line for each. A complete example is `Examples\MOOSE-Tasks.lua`.

- MOOSE counts a task as failed when its last pilot leaves. The window asks "Leave it?" first.
- The limit works only in our window. Players can still join a full task through MOOSE's F10 menu.

### Foothold

Load `CommsUI-Mission.lua` and `Examples\Foothold.lua` after Foothold's own scripts, for example at the end of the same trigger. You need to do this again for each new Foothold version.

- Players see Foothold's missions, strikes, transports and joint missions in tabs.
- Foothold has no joining. In our window players only sign up, so others can see who is on a mission. It does not change Foothold's rewards.
- Tested with Foothold Syria 6.7.8.1.

## 3. Cargo

Players open the Cargo window with **Left Ctrl + Left Shift + Left Alt + C**. It has four tabs: Troops, Crates, Nearby and On board.

Your CTLD script stays in charge of its zones, stock and weights, and its F10 menu keeps working. Players also find that menu as "CTLD menu" in the list of windows.

### MOOSE CTLD

Load MOOSE, then `CommsUI-Mission.lua`, then your own script. After you have made your CTLD object, add one line:

```text
CommsUI.cargo.moose(my_ctld)
```

With one CTLD for each side, use one line for each. A complete example is `Examples\MOOSE-CTLD.lua`. Tested with MOOSE CTLD 1.3.43 and 1.4.46.

### Standalone CTLD

Load `mist.lua`, `CTLD-i18n.lua`, `CTLD.lua` and `CommsUI-Mission.lua`, then a script with this one line:

```text
CommsUI.cargo.standalone()
```

This CTLD always loads every crate close by, and drops all of them. Tested with version 1.6.1.

### Your own cargo

Without a CTLD script, or beside one, you can offer cargo of your own. You give CommsUI a few functions. The complete example is `Demos\Demo-Cargo.lua`.

```lua
local boxes = {}                                          -- boxes on board, by the name of the unit

CommsUI.cargo.add {
  name      = "Ammunition",
  available = function(player) return { { id = "ammo", name = "Ammo box", weight = 200 } } end,
  onBoard   = function(player)
    local number = boxes[player.unit:getName()] or 0
    return number > 0 and { { id = "ammo", name = "Ammo box", weight = 200 * number, amount = number } } or {}
  end,
  check     = function(player, action, item)
    if player.unit:inAir() then return false, "Land first." end
    return true
  end,
  load      = function(player, item)
    boxes[player.unit:getName()] = (boxes[player.unit:getName()] or 0) + 1
    return true, "One box is on board."
  end,
  unload    = function(player, item)
    boxes[player.unit:getName()] = 0
    return true, "The boxes are out."
  end,
}
```

### Supply tasks

A task can end by itself when cargo has arrived. This works with both CTLD scripts and with your own cargo.

```lua
local ops = CommsUI.tasks.board("Kutaisi Supply", { side = "blue" })

ops:add { name = "Air defence for the outpost", deliver = { Avenger = 2, ["Rifle Squad"] = 1 }, to = "Outpost" }
```

- `deliver` has the names your cargo script uses. The number counts crates, or groups of troops. Without a number, one complete set is needed.
- `to` is a trigger zone, an airfield, a ship or another object.
- Any pilot of the side can deliver, also without joining.
- Cargo that was picked up at the same place does not count, and neither does cargo lost in a crash.
- The standalone CTLD does not tell which troops are on board, so there the name is always "Troops".

## 4. Make your own window

A window is one table for `CommsUI.window`. You describe what it shows, and CommsUI draws it, handles the keys and sends the clicks to the server. The complete example is `Demos\Demo-Window.lua`.

```lua
local gates = {
  { id = "north", name = "North gate", open = false },
  { id = "south", name = "South gate", open = true },
}

CommsUI.window {
  id      = "gates",
  title   = "GATES",
  columns = {
    { id = "name",  title = "Gate",  width = 60 },
    { id = "state", title = "State", width = 40, middle = true, colours = { Open = "good", Closed = "warning" } },
  },

  rows = function(player)
    local rows = {}
    for i, gate in ipairs(gates) do
      rows[i] = { id = gate.id, gate = gate, name = gate.name, state = gate.open and "Open" or "Closed", details = { "Ask before you close a gate." } }
    end
    return rows
  end,

  buttons = {
    { id = "switch",
      text    = function(player, row) return row.gate.open and "Close" or "Open" end,
      confirm = function(player, row) return row.gate.open and "Really close the " .. row.gate.name .. "?" or nil end,
      check   = function(player, row)
        if row.id == "south" and player.side ~= coalition.side.BLUE then return false, "Only blue can use this gate." end
        return true
      end,
      action  = function(player, row)
        row.gate.open = not row.gate.open
        return row.gate.name .. (row.gate.open and " is open." or " is closed.")
      end },
  },
}
```

**How it works**

- `rows` is asked for each player, so players can see different things.
- Every row needs its own `id`. For each column, put a value in the row under the column's `id`. You can put anything else in the row for your own use, such as `gate` here.
- `check` says whether the button can be used. When it returns false, the button is grey and shows your reason.
- `action` does the work. Return a text for the player. To refuse after all, return `false` and a reason.
- After a click the window is renewed by itself. If something changes at another moment, call `CommsUI.update("gates")`, or give the window `refresh = 5` to look every five seconds.
- `player` always has `id`, `name` and `side`. `CommsUI.unit(player)` gives the aircraft they sit in, or nil.

Players find your window in the list (Left Ctrl + Left Shift + X). You do not choose a key.

## 5. Checks, so players cannot cheat

Players only send which button they pressed on which row. Everything else happens in your script, on the server. CommsUI checks each click:

- The window must be open, and the row must be one this player can see at that moment.
- The button's `check` runs again. A click that is not allowed is refused, whatever the player's PC says.
- A click that arrives twice counts once.

**What you must do**

- Put every rule in `check`: the side, the place, the aircraft, the price.
- Do not use anything a player can choose freely, such as their name, to give special rights.
- In `action`, look again at whatever may have changed since, such as a unit that has been destroyed.

If a player leaves or changes side, `CommsUI.onPlayerLeft` tells you, so you can free what they held:

```lua
CommsUI.onPlayerLeft(function(player)
  env.info(player.name .. " has left")
end)
```

## 6. When something goes wrong

**Look in two logs**, both in `Saved Games\DCS\Logs`:

| Log | What it tells |
|---|---|
| `dcs.log` | Problems in the mission. Search for `[CommsUI]`. Lines with PROBLEM say which window, task or setting is wrong |
| `CommsUI.log` | Problems of the mod on that PC or server |

| What you see | What to do |
|---|---|
| Your window is not in the list | Is `CommsUI-Mission.lua` loaded before your script? Look for PROBLEM lines and for errors in your script in `dcs.log` |
| "DCS does not let CommsUI reach the mission" | Add the lines to `Config\autoexec.cfg` (see README.txt) and restart DCS |
| Your change does not show | Choose the script again in the Mission Editor and save the mission |
| "there is no setting called ..." | A spelling mistake in the name of a setting |
| "there is no group, unit, static or zone called ..." | The name differs from the one in the Mission Editor. Capitals count |
| "Something went wrong on the server." | Your own function has an error. `dcs.log` says which one and where |
| "Your CommsUI is version ..." | The player, the server and the mission must have versions that work together. The message says which one to install |
| "This is the mod's own file" | You chose `CommsUI.lua` in the Mission Editor. Choose `CommsUI-Mission.lua` |
| "CTLD has not set up this aircraft yet" | CTLD does not know this aircraft. With MOOSE CTLD, the name of the group must contain one of the texts in `CTLD:New` |

## 7. All commands and settings

### A window

`CommsUI.window { ... }`

| Setting | Meaning |
|---|---|
| `id` | Needed. Letters, numbers, `-` and `_`. Not `list`, `f10`, `radio`, `crew` or `ctld` |
| `title` | Needed. Shown on top |
| `columns` | Needed. 1 to 7 columns, each with `id`, `title`, and if you like `width`, `middle = true` and `colours` |
| `rows` | Needed. `function(player)` that returns a list of rows, at most 500 |
| `buttons` | At most 3 buttons |
| `pages` | At most 7 names of tabs. Each row then has `page = 1` and so on |
| `status` | `function(player)` that returns a line of text above the list |
| `refresh` | Looks for changes every so many seconds, 1 or more |
| `detailLines` | Lines of text below the list. 4 without this, at most 8 |

**A row** has an `id`, a value for each column, and if you like `details` (a list of lines), `page`, and `extra = true` when it should not be counted on its tab.

**A button** has an `id`, a `text` (a text or a function), an `action`, and if you like `check` and `confirm` (a question, or a function that returns one or nil).

**Colours** in a column: `colours = { Open = "good" }`. The names are `good` (green), `warning` (orange), `accent` (yellow), `muted` (grey) and `text` (white).

| Command | Meaning |
|---|---|
| `CommsUI.update("id")` | Something in this window has changed |
| `CommsUI.unit(player)` | The DCS Unit this player sits in, or nil |
| `CommsUI.onPlayerLeft(fn)` | Calls `fn(player)` when a player leaves or changes side |
| `CommsUI.version` | The version, as text |

### A board

`CommsUI.tasks.board("Name", { ... })`

| Setting | Meaning |
|---|---|
| `side` | `"blue"` or `"red"`. Blue without it |
| `limit` | Most pilots on each task |
| `tab` | The tab for its tasks. All tasking together can have five tabs |
| `tabs` | A list of tabs that are needed later in the mission |

`board:add { ... }` makes a task, `board:request { ... }` a request, and `board:tasks()` returns all open tasks.

### A task

| Setting | Meaning |
|---|---|
| `name` | Needed |
| `target` | What to destroy, or where to go |
| `deliver`, `to`, `within` | For a [supply task](#supply-tasks). `within` is the distance in metres that counts as arrived |
| `details` | A briefing, up to three lines in the window |
| `short` | A short name, for a radial menu that comes later |
| `tab` | The name of its tab |
| `limit` | Most pilots on this task |
| `aircraft` | `"airplane"`, `"helicopter"`, a DCS type name, or a list |
| `threat` | Your own word, or `false` for none |
| `position` | `false` hides the coordinates and the distance |
| `time` | Minutes until it ends as Failed |
| `auto` | `false`: it does not end by itself when the target is destroyed |
| `can` | `function(player, task)` that returns true, or false and a reason. May the player join? |
| `onJoin`, `onLeave` | `function(player, task)` |
| `onEnd` | `function(result, pilots, task)` |
| `remove` | `true` removes what is left of its targets a minute after the end. Or a list of names |
| `actions` | At most 9 buttons: `"mark"`, `"smoke"`, `"flare"`, or your own with `name`, `button`, `run(player, task)` and `can(player, task)` |

| Command | Meaning |
|---|---|
| `task:success(text)`, `task:fail(text)`, `task:cancel(text)` | Ends the task. The text is optional |
| `task:say(text)` | A message to its pilots |
| `task:set { ... }` | Changes settings |
| `task:pilots()` | A list of its pilots, each with `id`, `name`, `side` and `unit` |
| `task:deliveredBy()` | The names of all who delivered something |
| `task:place()` | Its position, with `x` and `z` |
| `task:isOpen()` | True until it has ended |

### A request

`board:request { ... }`

| Setting | Meaning | Without it |
|---|---|---|
| `name` | The text of the line | Needed |
| `spawn` and `zone` | Names of ground groups, and of trigger zones | One of `spawn`, `deliver` or `create` is needed |
| `deliver` and `to` | Asks for a supply task at one of these places | |
| `create` | `function(player)` that returns a task, or nil and a reason | |
| `task` | Settings for the new task, as in the table above | |
| `keepShape` | `true`: vehicles keep the places from the Mission Editor | Spread out at random |
| `most` | Open at the same time | 2, or 3 with `create` |
| `wait` | Seconds between two requests of the side | 30 |
| `playerWait` | Seconds before the same player can ask again | 300 |
| `idle` | Minutes without pilots until the task is cancelled. 0 for never | 10 |
| `join` | `false`: the player is not put on the task | On the task |
| `details`, `short`, `tab`, `aircraft`, `can` | As for a task | |

### Cargo

| Command | Meaning |
|---|---|
| `CommsUI.cargo.moose(my_ctld)` | MOOSE CTLD |
| `CommsUI.cargo.standalone()` | Standalone CTLD |
| `CommsUI.cargo.foothold()` | Foothold's CTLD |
| `CommsUI.cargo.add { ... }` | Your own cargo |
| `CommsUI.cargo.listen(fn)` | Calls `fn(event)` when cargo is taken on board or put down. The event has `what` ("loaded" or "unloaded"), `player`, `unit`, `cargo`, `name`, `troops`, `at` and `loads` |

**Your own cargo**

| Setting | Meaning |
|---|---|
| `name` | Needed |
| `side` | `coalition.side.BLUE` or `coalition.side.RED`. Without it, both |
| `available`, `onBoard` | Needed. `function(player)` that returns a list of items |
| `load`, `unload` | Needed. `function(player, item)` that returns true and a text, or false and a reason |
| `nearby` | `function(player)` that returns items on the ground close by |
| `pickUp`, `build` | `function(player, item)` for those. Give an item `action = "build"` for the Build button |
| `check` | `function(player, action, item)`. The action is "load", "unload", "pickUp" or "build" |
| `status` | `function(player)` that returns a text for the line above the list |

**An item** has an `id` and a `name`, and if you like `type`, `weight` (kg), `amount`, `note`, `button` (its text), `count` (a number, for supply tasks) and `troops = true` for the Troops tab. In all cargo functions, `player` also has `unit`.

### Other tasking systems

`CommsUI.tasks.connect { ... }` shows any other tasking system in the window.

```lua
local mine = {}

local link = CommsUI.tasks.connect {
  name  = "My tasking",
  tasks = function(player) return { { id = "1", name = "Escort the tanker", status = "Open", mine = mine[player.id] } } end,
  join  = function(player, task) mine[player.id] = true return true, "You joined." end,
  leave = function(player, task) mine[player.id] = nil return true, "You left." end,
}

link.finished("0", "Escort the convoy", "Success", 2, { "Ended before you came." })    -- a line on the Finished tab
```

A task can also have `threat`, `targets`, `pilots`, `distance`, `details`, `tab`, `actions` (each with `id`, `name` and `button`) and `leaveQuestion` (asked before the player leaves). The system can also have `side`, `tabs`, `check(player, what, task, action)`, `act(player, task, action)`, `lines(player)`, `use(player, line)` and `note(player)`.

---

Questions and problems: [github.com/I-MK84-I/CommsUI/issues](https://github.com/I-MK84-I/CommsUI/issues). Please attach `dcs.log` and `CommsUI.log`. For questions, you can also send a message to MK84 on Discord, on the official DCS server "DCS by Eagle Dynamics".

CommsUI is open source under the Apache License 2.0. If you use it in a mission, please mention it in the briefing.
