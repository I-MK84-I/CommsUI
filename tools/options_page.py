"""Writes the layout of CommsUI's page in DCS's Options, Special. Run: python3 tools/options_page.py
The names end the way DCS expects: a choice called deadZone has a deadZoneSlider, and deadZoneWidget shows its number."""
import json, os
HERE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
def widget(kind, skin, x, y, w, h, text="", **more):
    p = {"bounds": {"x": x, "y": y, "w": w, "h": h}, "enabled": True, "text": text, "tooltip": "", "visible": True, "zindex": 0, **more}
    return {"type": kind, "skin": {"params": {"name": skin}}, "params": p}
parts = {"titleLabel": widget("Static", "staticOptionsTitleSkin", 57, 42, 383, 18, "CommsUI")}
def note(name, y, text): parts[name + "Label"] = widget("Static", "staticOptionsCaptionSkin", 57, y, 860, 22, text)
def caption(name, y, text): parts[name + "Label"] = widget("Static", "staticOptionsCaptionSkin", 57, y, 210, 25, text)
def combo(name, y, tab): parts[name + "ComboList"] = widget("ComboList", "comboListSkin_options", 289, y, 180, 25, tabOrder=tab)
for i, (name, text) in enumerate((("radioStyle", "Radio"), ("crewStyle", "Ground Crew"), ("f10Style", "F10 menu"), ("ctldStyle", "CTLD"), ("cargoStyle", "Cargo"))):
    caption(name, 85 + 32 * i, text); combo(name, 85 + 32 * i, i)
note("help1", 249, "Wheel: press the window's key, look at an item, press the key again. Made for TrackIR.")
note("help2", 273, "In a helicopter, moving your head can move your hands on the controls. List may be better for CTLD and Cargo in a hover.")
caption("deadZone", 321, "Wheel: dead zone (degrees)")
parts["deadZoneSlider"] = widget("HorzSlider", "horzSliderSkin_options", 289, 317, 180, 30, range={"min": 4, "max": 20}, step=1, pageStep=2, value=8, tabOrder=5)
parts["deadZoneWidget"] = widget("Static", "staticOptionsSliderValueSkin", 480, 320, 50, 26, "8")
note("help3", 352, "How far you look away from the middle before an item is chosen. Make it larger if items light up by accident.")
caption("wheelSize", 400, "Wheel: size"); combo("wheelSize", 400, 6)
note("help4", 450, "Set the keys in Controls: choose CommsUI in the list of aircraft.")
panel = {"type": "Panel", "skin": {"params": {"name": "panelSkin"}}, "children": parts,
  "params": {"bounds": {"x": 0, "y": 0, "w": 974, "h": 600}, "enabled": True, "text": "", "tooltip": "", "visible": True, "zindex": 0}}
page = {"type": "Window", "skin": {"params": {"name": "windowSkin"}}, "children": {"containerPlugin": panel},
  "params": {"bounds": {"x": 0, "y": 0, "w": 1135, "h": 851}, "draggable": True, "enabled": True, "hasCursor": True, "lockFlow": False, "modal": False,
    "offscreen": False, "resizable": False, "text": "CommsUI", "zOrder": 0}}
def lua(v, pad=""):
    if isinstance(v, bool): return str(v).lower()
    if isinstance(v, (int, float)): return str(v)
    if isinstance(v, str): return json.dumps(v)
    return "{\n" + "".join(f'{pad}\t["{k}"] = {lua(x, pad + chr(9))},\n' for k, x in v.items()) + pad + "}"
open(HERE + "/mod/Mods/Services/CommsUI/Options/options.dlg", "w").write("dialog = " + lua(page) + "\n")
