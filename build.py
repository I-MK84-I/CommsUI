"""Joins the source files into what people install. Run: python3 build.py"""
import glob, os, re, shutil, zipfile
VERSION, PROTOCOL = "0.6.17", 1
HERE = os.path.dirname(os.path.abspath(__file__)); OUT = HERE + "/out"
read = lambda p: open(HERE + "/" + p, encoding="utf-8").read()
HEAD = """--[[
  CommsUI @VERSION@ - %s
  Mission windows that work alongside the DCS radio menu.

  https://github.com/I-MK84-I/CommsUI

  Copyright 2026 MK84
  Licensed under the Apache License, Version 2.0. You may not use this file except in compliance
  with the License. A copy is at http://www.apache.org/licenses/LICENSE-2.0
  Distributed on an "AS IS" BASIS, WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND.

%s
]]

"""
MOD = HEAD % ("mod for players and servers", """  Install : README.txt has the steps
  Log     : Logs\\CommsUI.log in your Saved Games folder for DCS
  It changes no DCS files, and opens no port. DCS's own radio menu stays as it is.""")
MISSION = HEAD % ("file for missions", """  Load this file in your mission first, then your own script. You do not need to change it.
  It is not the mod itself. Players and servers install that from its own zip.

    The complete guide is Guide.html in the mission kit. In short:

    CommsUI.window{ ... }         describes a window. Demo-Window.lua is a complete example
      id       = "name"             letters, numbers, - and _
      title    = "NAME"             shown on top
      columns  = { {id=, title=, width=, middle=, colours=}, ... }     1 to 7 columns
      rows     = function(player)   the rows this player sees. Each row is a table with an id, a value for
                                    each column and, if you like, details = { "line", "line" }
      buttons  = { ... }            at most 3. Each has an id, a text and an action = function(player, row),
                                    and if you like check = function(player, row) that returns true, or false
                                    and a reason, and confirm = "Are you sure?"
      pages    = { "One", "Two" }   up to 7 tabs. Each row then says where it belongs: page = 1
      status   = function(player)   one line of text above the list
      refresh  = seconds            look for changes this often while a player has the window open
    CommsUI.update("name")        call this after something in that window has changed
    CommsUI.onPlayerLeft(fn)      fn(player) runs when a player leaves the server or changes side
    CommsUI.unit(player)          the DCS Unit this player sits in, or nil

  Tasking. Players open it with LCtrl+LShift+LAlt+V.

    CommsUI.tasks.moose(controller)               MOOSE player tasking. One line for each PLAYERTASKCONTROLLER you made
    CommsUI.tasks.moose(controller, { limit = 4 })      the same, with at most 4 pilots on each task
    CommsUI.tasks.foothold()                      Foothold's missions. One line, after Foothold's own scripts
    local ops = CommsUI.tasks.board("Kutaisi Ops", { side = "blue" })      your own tasks. No MOOSE needed
    ops:add { name = "SA-6 at Senaki", target = "Senaki SA-6" }            a task. It ends when the target is destroyed
    ops:request { name = "Request CAS", spawn = { "Tanks", "Trucks" }, zone = "CAS area" }
                                                  a button that places a copy of one of these groups as a new task
    CommsUI.tasks.connect(system)                 any other tasking system

  Cargo. Players open it with LCtrl+LShift+LAlt+C.

    CommsUI.cargo.moose(my_ctld)                  MOOSE CTLD. One line for each CTLD object you made
    CommsUI.cargo.standalone()                    the standalone CTLD script. One line, after CTLD
    CommsUI.cargo.foothold()                      Foothold's CTLD, with its prices and ranks. One line, after Foothold's own scripts
    CommsUI.cargo.add { ... }                     your own cargo handling:
      name      = "Supplies"                        shown in the list
      side      = coalition.side.BLUE               if left out, both sides see it
      available = function(player)                  a list of items the player can get here
      onBoard   = function(player)                  a list of items the aircraft carries
      load      = function(player, item)            do it. Return true, or false and a reason
      unload    = function(player, item)            the same
      nearby, pickUp, build                         if you like: items on the ground, and what players can do with them
      check     = function(player, action, item)    if you like: true, or false and a reason. action is "load", "pickUp", "build" or "unload"
      An item is { id = "unique text", name = "Ammo" } and, if you like, type, weight (kg), amount, note, button (its text),
      count (a number, for supply tasks) and troops = true to show it on the Troops tab. Here "player" also has the unit.
    CommsUI.cargo.listen(fn)                      calls fn(event) when cargo is taken on board or put down
    ops:add { name = "Supplies", deliver = { Avenger = 2 }, to = "Outpost" }      a supply task. It ends when the cargo has arrived

  "player" is always a table: { id = number, name = text, side = coalition.side.BLUE or RED }
  Problems are written in dcs.log, and start with [CommsUI].""")

def join(folder, version, protocol, head):
    parts = [read(os.path.relpath(p, HERE)) for p in sorted(glob.glob(HERE + "/src/" + folder + "/*.lua"))]
    line = "-" * 75
    names = [os.path.basename(p)[3:-4] for p in sorted(glob.glob(HERE + "/src/" + folder + "/*.lua"))]
    text = head + "\n".join(f"{line}\n-- PART: {n}\n{line}\n{p}" for n, p in zip(names, parts))
    return text.replace("@VERSION@", version).replace("@PROTOCOL@", str(protocol))

def save(path, text):
    os.makedirs(os.path.dirname(path), exist_ok=True); open(path, "w", encoding="utf-8", newline="\r\n").write(text)

def pack(folder, name):
    with zipfile.ZipFile(f"{OUT}/{name}", "w", zipfile.ZIP_DEFLATED) as z:
        for root, _, files in os.walk(folder):
            for f in sorted(files): z.write(os.path.join(root, f), os.path.relpath(os.path.join(root, f), folder))

def mod(folder, version, protocol, papers=True):
    save(folder + "/Scripts/Hooks/CommsUI.lua", join("mod", version, protocol, MOD))
    if not papers: return
    for root, _, files in os.walk(HERE + "/mod"):
        for f in files:
            p = os.path.join(root, f)
            if f.endswith(".png"):
                to = folder + "/" + os.path.relpath(p, HERE + "/mod"); os.makedirs(os.path.dirname(to), exist_ok=True); shutil.copy(p, to); continue
            save(folder + "/" + os.path.relpath(p, HERE + "/mod"), open(p).read().replace("@VERSION@", version))
    save(folder + "/README.txt", read("README.txt").replace("@VERSION@", version))
    legal(folder + "/Mods/Services/CommsUI"); legal(folder)      # once with the mod, and once where people look

def legal(folder):
    for f in ("LICENSE", "NOTICE"): save(f"{folder}/{f}.txt", read(f))
    save(f"{folder}/NAME-POLICY.txt", read("NAME-POLICY.md"))

shutil.rmtree(OUT, ignore_errors=True); os.makedirs(OUT)
W = OUT + "/work"
mod(W + "/mod", VERSION, PROTOCOL); pack(W + "/mod", f"CommsUI-{VERSION}.zip")
save(W + "/server/Scripts/Hooks/CommsUI.lua", join("mod", VERSION, PROTOCOL, MOD)); legal(W + "/server")
save(W + "/server/README.txt", read("README-server.txt").replace("@VERSION@", VERSION)); pack(W + "/server", f"CommsUI-Server-{VERSION}.zip")
save(W + "/older/Scripts/Hooks/CommsUI.lua", join("mod", "0.6.9", PROTOCOL, MOD))
mod(W + "/wrong", "0.0.9", 0, False); pack(W + "/wrong", "CommsUI-wrong-version-for-test.zip")
save(W + "/kit/CommsUI-Mission.lua", join("mission", VERSION, PROTOCOL, MISSION)); legal(W + "/kit")
for f in os.listdir(HERE + "/examples"): save(W + "/kit/Examples/" + f, read("examples/" + f))
for f in os.listdir(HERE + "/demos"): save(W + "/kit/Demos/" + f, read("demos/" + f))

# The guide is written in Markdown, and becomes one web page
import markdown
STYLE = """:root{color-scheme:light dark;--back:#fff;--text:#1d2630;--line:#d5dce2;--soft:#f2f5f7;--link:#1f5f96}
@media (prefers-color-scheme:dark){:root{--back:#141a20;--text:#e8edf2;--line:#33404c;--soft:#1d252d;--link:#8dc1ec}}
body{background:var(--back);color:var(--text);font:16px/1.6 system-ui,"Segoe UI",sans-serif;max-width:52rem;margin:0 auto;padding:2rem 1.25rem 5rem}
h1,h2,h3{line-height:1.25;margin:2.2em 0 .6em}h1{margin-top:0}h2{border-top:1px solid var(--line);padding-top:1.4em}a{color:var(--link)}
code{font:.9em/1.5 Consolas,monospace;background:var(--soft);padding:.1em .3em;border-radius:3px}pre{background:var(--soft);border:1px solid var(--line);border-radius:6px;padding:.9em 1.1em;overflow-x:auto}
pre code{padding:0;background:none}table{border-collapse:collapse;width:100%;margin:1em 0}th,td{border:1px solid var(--line);padding:.45em .7em;text-align:left;vertical-align:top}th{background:var(--soft)}
li{margin:.25em 0}img{max-width:100%;border-radius:6px;display:block;margin:1.2em 0}hr{border:0;border-top:1px solid var(--line);margin:2.5em 0}"""
# The code of the tutorial is kept once, in parts. The text and the files for each step are made from it
PARTS = dict((n, c.strip("\n")) for n, c in re.findall(r"^--## (\w+)\n(.*?)(?=^--## |\Z)", read("docs/Tutorial-code.lua"), re.S | re.M))
STEPS = {"after step 4": "board task1", "after step 5": "board task2", "after step 6": "board task2 request", "after step 7": "board task2 request window", "finished": "board task3 request window"}
code = lambda names: "\n\n".join(PARTS[n] for n in names.split())
def fill(text):
    def picture(m):
        import base64
        return f'![{m.group(2)}](data:image/png;base64,{base64.b64encode(open(HERE + "/docs/pictures/" + m.group(1) + ".png", "rb").read()).decode()})'
    text = re.sub(r"\{\{picture (\w+) (.+?)\}\}", picture, text)
    return re.sub(r"\{\{([\w ]+)\}\}", lambda m: "```lua\n" + code(m.group(1)) + "\n```", text)

def page(name, source, title):
    slug = lambda text, _: re.sub(r"[^\w\- ]", "", text.lower()).replace(" ", "-")       # as GitHub makes them
    body = markdown.markdown(fill(read(source)).replace("@VERSION@", VERSION), extensions=["tables", "fenced_code", "toc", "sane_lists"], extension_configs={"toc": {"slugify": slug}})
    for link in re.findall(r'href="#([^"]+)"', body): assert f'id="{link}"' in body, "no heading for the link " + link
    save(name, f'<!DOCTYPE html>\n<html lang="en">\n<head>\n<meta charset="utf-8">\n<meta name="viewport" content="width=device-width, initial-scale=1">\n<title>{title}</title>\n<style>{STYLE}</style>\n</head>\n<body>\n{body}\n</body>\n</html>\n')
page(W + "/kit/Guide.html", "docs/Guide.md", "CommsUI guide for mission makers")
page(W + "/kit/Tutorial.html", "docs/Tutorial.md", "Your first CommsUI mission")
for step, names in STEPS.items(): save(f"{W}/kit/Tutorial/MyMission {step}.lua", code(names) + "\n")

import dcs
from dcs import action, triggers
from dcs.mission import StartType
from dcs.countries import CombinedJointTaskForcesBlue as B, CombinedJointTaskForcesRed as R
def mission(name, title, scripts, text, extra=None):
    m = dcs.Mission(dcs.terrain.Caucasus()); blue, red = B(), R(); m.coalition["blue"].add_country(blue); m.coalition["red"].add_country(red)
    A = m.terrain.airports; ap = A["Kobuleti"]; ap.set_blue(); A["Batumi"].set_blue(); A["Senaki-Kolkhi"].set_blue(); A["Sochi-Adler"].set_red(); A["Gudauta"].set_red()
    for n, t, k in (("Su-25T", dcs.planes.Su_25T, 2), ("FA-18C", dcs.planes.FA_18C_hornet, 2), ("UH-1H", dcs.helicopters.UH_1H, 1), ("CH-47F", dcs.helicopters.CH_47Fbl1, 1)):
        for i in range(1, k + 1):
            g = m.flight_group_from_airport(blue, f"{n} {i}", t, ap, start_type=StartType.Warm); g.set_client(); g.units[0].name = f"{n} {i}"
    g = m.flight_group_from_airport(red, "Red Su-25T 1", dcs.planes.Su_25T, A["Sochi-Adler"], start_type=StartType.Warm); g.set_client(); g.units[0].name = "Red Su-25T 1"
    if extra: extra(m, blue, red, ap)
    t = triggers.TriggerStart(comment="Load the scripts")
    for f in scripts: t.actions.append(action.DoScriptFile(m.map_resource.add_resource_file(f)))
    m.triggerrules.triggers.append(t); m.set_sortie_text(title); m.set_description_text(title + "\n\n" + text); m.save(f"{OUT}/{name}.miz")
K, D = W + "/kit/", W + "/kit/Demos/"
def zone(m, name, x, y, radius): m.triggers.add_triggerzone(dcs.mapping.Point(x, y, m.terrain), radius, name=name)
def for_tasks(m, blue, red, base):
    V, S, home = dcs.vehicles, m.terrain.airports["Senaki-Kolkhi"].position, m.terrain.airports["Kutaisi"].position
    for name, x, y, radius in (("Kutaisi area", home.x, home.y, 3000), ("Senaki South", S.x - 9000, S.y + 2000, 3500), ("Poti East", S.x - 6000, S.y - 14000, 3500)): zone(m, name, x, y, radius)
    for name, types, dx, dy, late in (("Convoy", [V.Unarmed.KAMAZ_Truck] * 4, -3000, -6000, False), ("Air Defence", [V.AirDefence.Osa_9A33_ln] * 2, 3500, -3500, False), ("Depot", [V.Unarmed.Ural_375] * 3, 3000, 5000, False),
                                      ("Tanks", [V.Armor.T_55] * 4, 0, 30000, True), ("Trucks", [V.Unarmed.Ural_375] * 4 + [V.AirDefence.ZU_23_Emplacement], 500, 30000, True)):
        g = m.vehicle_group_platoon(red, name, types, dcs.mapping.Point(S.x + dx, S.y + dy, m.terrain)); g.name = name; g.late_activation = late
def for_cargo(m, blue, red, base):
    zone(m, "supply", base.position.x, base.position.y, 2500); zone(m, "outpost", base.position.x + 500, base.position.y + 5000, 400)
def for_tutorial(m, blue, red, base):
    V, S = dcs.vehicles, m.terrain.airports["Senaki-Kolkhi"].position
    for name, types, x, y, late in (("Supply trucks", [V.Unarmed.KAMAZ_Truck] * 4, base.position.x + 9000, base.position.y + 14000, False), ("Reserve tanks", [V.Armor.T_55] * 4, S.x, S.y + 30000, True)):
        g = m.vehicle_group_platoon(red, name, types, dcs.mapping.Point(x, y, m.terrain)); g.name = name; g.late_activation = late
    zone(m, "Tank valley", S.x - 9000, S.y + 2000, 3000); zone(m, "Training range", base.position.x + 6000, base.position.y + 3000, 1000)
shutil.copy(K + "Tutorial/MyMission finished.lua", W + "/MyMission.lua")
mission("MyMission finished", "My first CommsUI mission", [K + "CommsUI-Mission.lua", W + "/MyMission.lua"], "The finished mission of the tutorial. Take a slot and press LCtrl+LShift+LAlt+V for the Tasking window.", for_tutorial)
shutil.move(OUT + "/MyMission finished.miz", K + "Tutorial/")
mission("Demo-Window", "CommsUI demo: windows", [K + "CommsUI-Mission.lua", D + "Demo-Window.lua"], "Take a slot and press LCtrl+LShift+X for the list of windows.")
mission("Demo-Tasks", "CommsUI demo: tasks", [K + "CommsUI-Mission.lua", D + "Demo-Tasks.lua"], "Take a slot and press LCtrl+LShift+LAlt+V for the Tasking window. Try the truck convoy first.", for_tasks)
mission("Demo-Cargo", "CommsUI demo: cargo", [K + "CommsUI-Mission.lua", D + "Demo-Cargo.lua"], "Take a helicopter and press LCtrl+LShift+LAlt+C for the Cargo window. Bring two boxes of medical supplies to the outpost, about 5 km east of the base (green smoke).", for_cargo)
for name in ("Demo-Window", "Demo-Tasks", "Demo-Cargo"): shutil.move(f"{OUT}/{name}.miz", D)
pack(W + "/kit", f"CommsUI-mission-kit-{VERSION}.zip")
print(sorted(os.listdir(OUT)), len(join("mod", VERSION, PROTOCOL, MOD).splitlines()), "lines in the mod")
