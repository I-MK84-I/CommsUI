-- Colours and lettering. Plain colours only, no DCS artwork.
Look.COLOUR = {
  back = "0x141a20f0", header = "0x0b0f13ff", line = "0x33404cff",
  row = "0x1b232bff", rowAlt = "0x212a33ff", rowChosen = "0x2c5a86ff",
  text = "0xe8edf2ff", muted = "0x9aa8b5ff", good = "0x7fd08aff",
  warning = "0xe59a4cff", accent = "0xf2c14eff", clear = "0x00000000",
  button = "0x2a3540ff", buttonOver = "0x394855ff", buttonDown = "0x1c252dff", buttonOff = "0x1a2026ff",
  off = "0x66727dff",
}

do
  local COLOUR = Look.COLOUR
  local FONT, BOLD = "DejaVuLGCSansCondensed.ttf", "DejaVuLGCSansCondensed-Bold.ttf"
  local scale, styles = 1, {}              -- each style is built once and reused

  -- Sizes are written for a screen 1080 pixels high, and grow with the screen
  function Look.fitTo(screenHeight)
    local wanted = math.max(1, math.min(2, screenHeight / 1080))
    if wanted ~= scale then scale, styles = wanted, {} end
  end
  function Look.px(value) return math.floor(value * scale + 0.5) end

  local function background(colour, border)
    local b = { center_center = colour }
    if border then
      b.insets = { left = 1, right = 1, top = 1, bottom = 1 }
      for _, side in ipairs({ "left_top", "center_top", "right_top", "left_center", "right_center",
                              "left_bottom", "center_bottom", "right_bottom" }) do b[side] = border end
    end
    return b
  end

  local function writing(colour, bold, size, align)
    align = align or "min"
    return { font = bold and BOLD or FONT, fontSize = Look.px(size), color = colour, blur = 0,
      horzAlign = { type = align, offset = align == "min" and Look.px(8) or 0 },
      vertAlign = { type = "middle", offset = 0 }, shadowOffset = { horz = 0, vert = 0 } }
  end

  local function style(key, build)
    if not styles[key] then styles[key] = build() end
    return styles[key]
  end

  -- A field that looks the same in every state. kind is "Static" or "Button"
  function Look.flat(kind, back, colour, bold, size, align)
    return style(table.concat({ kind, back, colour, tostring(bold), size, align or "min" }, "|"), function()
      local look = { bkg = background(back), text = writing(colour, bold, size, align) }
      return { version = 1, skinData = { type = kind, params = { textWrapping = false, textLineHeight = 0 },
        states = { released = { look, look }, hover = { look }, pressed = { look }, disabled = { look } } } }
    end)
  end

  function Look.button(marked)
    return style("button|" .. tostring(marked == true), function()
      local border = marked and COLOUR.accent or COLOUR.line
      local function look(back, colour) return { bkg = background(back, border), text = writing(colour, true, 13, "middle") } end
      local normal = look(COLOUR.button, COLOUR.text)
      return { version = 1, skinData = { type = "Button", params = {}, states = {
        released = { normal, normal }, hover = { look(COLOUR.buttonOver, COLOUR.text) },
        pressed = { look(COLOUR.buttonDown, COLOUR.text) }, disabled = { look(COLOUR.buttonOff, COLOUR.off) } } } }
    end)
  end

  function Look.frame(skin, headerHeight)
    skin.skinData.params.headerHeight = headerHeight
    skin.skinData.states.released[1].bkg = background(COLOUR.back, COLOUR.line)
    for _, state in pairs(skin.skinData.skins.header.skinData.states) do
      for _, look in pairs(state) do look.bkg, look.text = background(COLOUR.header), writing(COLOUR.text, true, 13) end
    end
    return skin
  end
end
