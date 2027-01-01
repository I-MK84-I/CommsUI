# Your first CommsUI mission, step by step

Version @VERSION@, by MK84. This tutorial starts with an empty map and ends with a small mission that has tasks to join, tasks on request, and a window of your own. You do not need to know Lua: you copy the code, and each step says what it does.

After every step you fly for a minute to see that it works. If it does not, stop there and fix it first. Each step says what to check.

**The steps**

1. [Get ready](#step-1-get-ready)
2. [An empty mission with one aircraft](#step-2-an-empty-mission-with-one-aircraft)
3. [Add CommsUI](#step-3-add-commsui)
4. [Your first task](#step-4-your-first-task)
5. [A briefing and buttons](#step-5-a-briefing-and-buttons)
6. [Tasks on request](#step-6-tasks-on-request)
7. [A window of your own](#step-7-a-window-of-your-own)
8. [Finish it](#step-8-finish-it)
9. [Play it with others](#step-9-play-it-with-others)

**If you get lost:** the `Tutorial` folder of this kit has the script as it should be after each step, and the finished mission. Compare yours with those.

## Step 1: Get ready

**Install the mod**

1. Install CommsUI as `README.txt` in the mod's zip says, under "Players".
2. Also do the steps under "Single player and hosting from your own PC" in that file. They add a few lines to a settings file. Without them, CommsUI cannot reach missions on your own PC.
3. Restart DCS.

**Make a folder for your mission**

1. Make a new folder somewhere easy to find, for example `Documents\My CommsUI mission`.
2. Copy `CommsUI-Mission.lua` from this kit into it.

**Show the ends of file names.** In Windows, open the folder and turn on View, Show, File name extensions. Otherwise a script can turn into `MyMission.lua.txt` without you noticing.

## Step 2: An empty mission with one aircraft

1. In DCS, open the **Mission Editor** and choose **FILE**, **NEW**. Pick the **Caucasus** map, which everybody has, and confirm the coalitions as they are.
2. Find the airfield **Kobuleti**, on the coast of the Black Sea in the south-east of the map.
3. Click the airplane in the toolbar on the left, then click on Kobuleti.
4. Set this in the panel on the right:

| Field | Set it to |
|---|---|
| COUNTRY | A blue country, such as USA |
| TYPE | An aircraft you can fly. The free Su-25T is fine |
| SKILL | **Player** |
| First waypoint, TYPE | **Takeoff from parking hot** |

5. Save the mission in your new folder as `MyMission.miz`.
6. Fly it with **FLIGHT**, **FLY MISSION**.

**Check:** you sit in your aircraft at Kobuleti with the engines running. Then go back to the Mission Editor.

## Step 3: Add CommsUI

A mission runs scripts through a trigger. You make one trigger that loads the CommsUI file.

1. Open **Set rules for trigger** in the toolbar on the left. The window has three columns: triggers, conditions and actions.
2. In the first column, press **NEW**. Set TYPE to **4 MISSION START**, and give it the name `Load scripts`.
3. Leave the middle column empty. A trigger of this type with a condition does not run.
4. In the third column, press **NEW**. Set the action to **DO SCRIPT FILE**.
5. Press **OPEN** and choose `CommsUI-Mission.lua` in your folder.
6. Save the mission and fly it.
7. Press **Left Ctrl + Left Shift + X**.

**Check:** you see a list with the F10 menu, Radio, Ground crew and CTLD. These windows always work. Then open `Saved Games\DCS\Logs\CommsUI.log` with Notepad. Near the end it says **This mission uses CommsUI**.

| If not | Then |
|---|---|
| No list appears | The mod is not installed. Repeat step 1 |
| The log says "DCS does not let CommsUI reach the mission" | The lines in `Config\autoexec.cfg` are missing. See README.txt, under "Single player and hosting from your own PC", then restart DCS |
| The log says "This mission does not use CommsUI" | The trigger did not load the file. Check that its type is MISSION START, that it has no condition, and that you chose `CommsUI-Mission.lua` |

## Step 4: Your first task

**Place a target**

1. Click the ground vehicle in the toolbar on the left, then click on open ground about 10 nautical miles inland from Kobuleti.
2. Choose a **red** country, such as Russia.
3. Give the group the name **`Supply trucks`**. The script finds the group by this name, so type it exactly like this. Capitals count.
4. Set the number of units to 4, and choose a truck as the TYPE of each, such as Truck KAMAZ or Ural.

**Write the script**

Open Notepad, paste these lines, and save the file in your folder as `MyMission.lua`. In the Save window, choose "All files" as the type.

{{board task1}}

The first line makes a board. That is a list of tasks for one side. The second line puts a task on it, with your group as the target.

**Load it in the mission**

1. Open your trigger `Load scripts` again.
2. In the third column, press **NEW** for a second action, also **DO SCRIPT FILE**, and choose `MyMission.lua`.
3. The order counts: `CommsUI-Mission.lua` is first, `MyMission.lua` is second.
4. Save and fly.

**Check:** press **Left Ctrl + Left Shift + Left Alt + V**. The Tasking window shows your task, with the distance, the threat and four targets. Press **Join** (F9). The task is now also on the My Task tab (F7).

{{picture task The Tasking window with your first task}}

You typed only a name and a target. CommsUI worked out the rest, and it will end the task as Success when all four trucks are destroyed.

**If the task is missing:** open `Saved Games\DCS\Logs\dcs.log` and search for `[CommsUI]`. A line with PROBLEM says what is wrong. The most common one is that the group has another name than in the script.

## Step 5: A briefing and buttons

Now give the task a briefing, and buttons for the pilots on it.

In `MyMission.lua`, replace the line that starts with `ops:add` by this:

{{task2}}

- `details` is the briefing.
- `actions` are buttons on the My Task tab. `"mark"` and `"smoke"` are ready-made.
- The third button is one of your own. `run` is what happens when a pilot presses it. This one blows up a truck, so you can test the end of the task without firing a shot.

**Put the new version in the mission.** This is the step that people forget. The mission keeps its own copy of your script, so after every change:

1. Save the file in Notepad.
2. In the Mission Editor, open the trigger, click the action with `MyMission.lua`, press **OPEN** and choose the file again.
3. Save the mission.

**Check:** fly, open Tasking and join the task. On My Task, try Mark and look at the F10 map. Then press **Blow up** until no truck is left. One explosion can hit two. The task ends after a few seconds, and the Finished tab (F8) says Success.

## Step 6: Tasks on request

Next, a button that makes a new task when a player asks for one. It needs a group to copy, and a place to put the copies.

**The group to copy**

1. Place another red vehicle group anywhere on the map. Name it **`Reserve tanks`**, and give it four tanks.
2. Tick **LATE ACTIVATION** in its panel. The group then never appears itself. Only its copies do.

**The place**

1. Choose the **trigger zone** in the toolbar on the left, and click on a wide, open and flat area.
2. Name the zone **`Tank valley`**, and set its radius to 3000 metres or about 10,000 feet. Players see this name.

**The script**

Add this at the end of `MyMission.lua`:

{{request}}

Load the script in the mission again (step 5), save and fly.

**Check:** the last line of the Tasking window is "Request a tank hunt". Choose it and press **Request**. You are on a new task, and the tanks stand at a random spot in Tank valley, away from trees and buildings.

{{picture request The request is the last line, and its button makes a new task}}

A player can ask again after five minutes. If nobody is on the task for ten minutes, it is cancelled. You can change both, see the [guide](Guide.html#a-request).

## Step 7: A window of your own

Tasking is a ready-made window. You can also make one yourself. Yours will have a list of places, and a button that puts green smoke on them.

**One more place:** make a second trigger zone named **`Training range`**, wherever you like.

Add this at the end of `MyMission.lua`:

{{window}}

It looks like a lot, but a window always has the same parts:

| Part | In plain words |
|---|---|
| `places` | Your own list. CommsUI does not know it |
| `columns` | The headings of the table |
| `rows` | What the player sees now. For each place: a name, and whether smoke is burning |
| `check` | May the button be used? If not, it turns grey and shows the reason |
| `action` | What happens when it is pressed. The text goes to the player |
| `refresh = 5` | Look for changes every five seconds, because the smoke stops by itself |

Load the script in the mission again, save and fly.

**Check:** press **Left Ctrl + Left Shift + X** and choose SMOKE. Choose Tank valley and press **Smoke**. The list says Burning, and the button turns grey. Choose the line once more to see why: "There is smoke already."

{{picture window Your own window}}

## Step 8: Finish it

The Blow up button was only for testing, so take it out. At the same time, limit the task to four pilots, and tell everybody when it has ended.

Replace the whole `ops:add { ... }` part from step 5 by this:

{{task3}}

`onEnd` runs when the task ends. This one shows a message to everybody. Your mission could also give a reward here, or start the next task.

**Your script is complete.** It should look like this:

{{board task3 request window}}

Load it in the mission, save, and fly your mission for real.

## Step 9: Play it with others

1. Change the SKILL of your aircraft from Player to **Client**, and add more aircraft with skill Client. Give each its own group.
2. Save the mission. Everything it needs from this kit is now inside it.
3. The server needs CommsUI too. Use the zip `CommsUI-Server`, and follow its `README.txt`.
4. Every player needs the mod as well. In the server's `Config\CommsUI-server.lua` you can fill in where to download it, and choose what happens to players without it.
5. Say in your briefing that the mission uses CommsUI, and that **Left Ctrl + Left Shift + X** opens the list of windows.

## What next?

- **More for your tasks:** time limits, only helicopters, several tabs, your own rules. See [your own tasks](Guide.html#your-own-tasks) in the guide.
- **Cargo:** connect your CTLD script with one line, or make supply tasks. See [cargo](Guide.html#3-cargo).
- **MOOSE or Foothold:** one line for each. See [tasking](Guide.html#2-tasking).
- **Before you share your own windows:** read [how to keep players from cheating](Guide.html#5-checks-so-players-cannot-cheat).
- **Three more missions to look at** are in the `Demos` folder.
