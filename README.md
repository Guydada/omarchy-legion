<h1><img src="assets/legion-banner.svg" width="820" alt="Omarchy Legion — display controls for Lenovo Y34wz-30"></h1>

[![Omarchy 4.6.1](https://img.shields.io/badge/Omarchy-4.6.1-81a1c1)](https://omarchy.org/) [![GPL-3.0-or-later](https://img.shields.io/badge/license-GPL--3.0--or--later-a3be8c)](LICENSE)

Control picture settings, screen color and six-zone lighting on your **Lenovo Legion Y34wz-30** from the Omarchy bar. The palette icon sits beside Display and hides when the monitor disconnects.

<img src="assets/picture.png" width="320" alt="Picture modes and monitor controls"> <img src="assets/color.png" width="320" alt="Screen color preset and RGB gains">

Opening a tab only reads settings. Drag, scroll or use arrow keys to adjust sliders live. Mode selections apply immediately. Picture and Color check the monitor’s response after you pause.

## Start here

| Goal | Action |
| --- | --- |
| Picture | Select game mode, monitor HDR, dynamic contrast or scaling. Adjust screen brightness, contrast and speaker volume. |
| Color | Select a preset or adjust RGB gain. Some modes lock individual controls. |
| Connect lighting | Use USB-C with data, or HDMI/DisplayPort plus USB-B upstream. Route the USB hub to this computer. |
| Set one color | Click the leftmost swatch beside brightness. Drag in the color field or enter six hex digits. |
| Edit a zone | Click a numbered swatch. Use the palette icon to show or hide the presets and zones. |
| Follow the desktop | Choose **Sync theme**. Select a preset or edit a color to stop following. |
| Save a favorite | Open **Saved palettes**, enter a name and save. Click a saved row to restore its colors and brightness. |
| Turn the strip off | Click the power icon. Screen brightness stays unchanged. |

## Install

Tested with Omarchy 4.6.1 on ARM64 Linux. Requires Python 3.11+ and GNU coreutils. Picture and Color use `ddcutil` (tested with 3.0.2) over the video cable. Enable DDC/CI in the monitor menu. USB is only needed for lighting.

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

## Update

```sh
omarchy plugin update guydada.legion
```

If the previous panel is still visible, run `omarchy restart shell`.

## Credits

Picture modes use [Lenovo’s model-specific tables](https://github.com/Guydada/OpenDisplay-Lenovo/blob/e8f79e3120af6156bcd9ee41cd14218d05d6370f/Providers/ExperimentalLifecycleProvider/Sources/LenovoPictureSetting.swift) and the [Linux register reference](https://github.com/Ferroman/lenovo-y34wz-cli/blob/28705fe98007a24f11d0eea9462b1c1228d02806/docs/reference.md).

The [Linux controller](legion.py) and [test fixtures](tests/) adapt [OpenDisplay-Lenovo](https://github.com/Guydada/OpenDisplay-Lenovo/tree/e8f79e3120af6156bcd9ee41cd14218d05d6370f), a fork of [OpenDisplay](https://github.com/aquitaine/OpenDisplay). See [design decisions](DECISIONS.md) and [security](SECURITY.md).
