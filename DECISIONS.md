# Design decisions

- **Standalone bar widget.** Omarchy 4.6.1 exposes Display as a widget without a child plugin slot. Cloning it would require maintaining a second copy of the native display controls.
- **USB static lighting first.** The vendor feature report has independent fixtures. DDC picture controls and continuous animation need separate hardware tests. No idle worker or background polling.
- **Explicit preview and apply.** USB palette readback remains unverified. Keep the last successful request separate from a saved favorite. Theme changes send colors only after Sync.
- **Exact hardware binding.** A unique matching display and controller plus an exact report descriptor are required. Reject unknown firmware layouts and recheck the open file descriptor before transmission.
- **Live edits (0.2.0).** Supersedes preview and apply. Match the OpenDisplay Lenovo quick row with a swatch, brightness slider and inline HSV picker. Keep one USB operation in flight and retain only the latest drag position. Opening a picker is read-only. Saved palettes are local snapshots, independent of theme sync.
- **Independent DDC/CI controls (0.3.0).** Bind the DRM connector and the model selected by ddcutil independently of USB. Read back after changes. Keep the input and overdrive informational because switching sources can strand the desktop and some overdrive writes clamp. Leave unverified indexed settings, power and factory reset out.
- **Live DDC edits (0.3.1).** Send the first change immediately and keep only the latest waiting value per control. The bar owns pending work across popup closes. A 240 ms pause triggers readback of edited sliders or a full read after mode changes. Per-tick full reads and disabled controls blocked new input.
