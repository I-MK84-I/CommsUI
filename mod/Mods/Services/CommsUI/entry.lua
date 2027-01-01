-- CommsUI: adds its own section to DCS's Controls screen, and its own page to Options, Special. It contains no program code.
-- Copyright 2026 MK84. Licensed under the Apache License, Version 2.0. See LICENSE.txt.
declare_plugin("CommsUI by MK84", {
  installed     = true,
  dirName       = current_mod_path,
  displayName   = _("CommsUI"),
  shortName     = "CommsUI",
  fileMenuName  = _("CommsUI"),
  version       = "@VERSION@",
  state         = "installed",
  info          = _("Mission windows that work alongside the DCS radio menu."),
  InputProfiles = { ["CommsUI"] = current_mod_path .. "/Input" },
  Options       = { { name = _("CommsUI"), nameId = "CommsUI", dir = "Options", CLSID = "{CommsUI options}",
                      icon = current_mod_path .. "/Options/icon.png", allow_in_simulation = true } },
})
plugin_done()
