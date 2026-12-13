<h1><img src="assets/legion-banner.svg" width="820" alt="Omarchy Legion — six-zone lighting for Lenovo Y34wz-30"></h1>

[![Omarchy 4.6.1](https://img.shields.io/badge/Omarchy-4.6.1-81a1c1)](https://omarchy.org/) [![GPL-3.0-or-later](https://img.shields.io/badge/license-GPL--3.0--or--later-a3be8c)](LICENSE)

Control the light strip behind your **Lenovo Legion Y34wz-30** from the Omarchy bar. Pick one color, edit six zones or follow your desktop theme. The palette icon sits beside Display and hides when the monitor disconnects.

<img src="assets/picker.png" width="340" alt="Spectrum with the inline picker open for Zone 2">

*Preview with sample colors. Changes are sent live. Opening the picker leaves the strip unchanged.*

## Start here

| Goal | Action |
| --- | --- |
| Connect | Use USB-C with data, or HDMI/DisplayPort plus USB-B upstream. Route the USB hub to this computer. |
| Set one color | Click the leftmost swatch beside brightness. Drag in the color field or enter six hex digits. |
| Edit a zone | Click a numbered swatch. Use the palette icon to show or hide the presets and zones. |
| Follow the desktop | Choose **Sync theme**. Select a preset or edit a color to stop following. |
| Save a favorite | Open **Saved palettes**, enter a name and save. Click a saved row to restore its colors and brightness. |
| Turn the strip off | Click the power icon. Screen brightness stays unchanged. |

## Install

Tested with Omarchy 4.6.1 on ARM64 Linux. Requires Python 3.11+ and GNU coreutils.

```sh
omarchy plugin add https://github.com/Guydada/omarchy-legion.git
omarchy plugin enable guydada.legion --after omarchy.monitor
```

If the panel asks for USB access, review the [udev rule](udev/70-legion-lighting.rules). It grants the active desktop user access to the matching Lenovo controller.

```sh
cd ~/.config/omarchy/plugins/guydada.legion
sudo install -m 0644 udev/70-legion-lighting.rules /etc/udev/rules.d/
sudo udevadm control --reload-rules
```

Reconnect the upstream USB cable and select **Check USB**. If the KVM is on another computer, switch it back first. A successful send means Linux accepted the request. The strip has no verified color readback.

## Credits

The [Linux controller](legion.py) and [test fixtures](tests/) adapt [OpenDisplay-Lenovo](https://github.com/Guydada/OpenDisplay-Lenovo/tree/e8f79e3120af6156bcd9ee41cd14218d05d6370f), a fork of [OpenDisplay](https://github.com/aquitaine/OpenDisplay). See [design decisions](DECISIONS.md) and [security](SECURITY.md).
