# Design decisions

- **Standalone bar widget.** Omarchy 4.6.1 exposes Display as a widget without a child plugin slot. Cloning it would require maintaining a second copy of the native display controls.
- **USB static lighting first.** The vendor feature report has independent fixtures. DDC picture controls and continuous animation need separate hardware tests. No idle worker or background polling.
- **Explicit preview and apply.** USB palette readback remains unverified. Keep the last successful request separate from a saved favorite. Theme changes send colors only after Sync.
- **Exact hardware binding.** A unique matching display and controller plus an exact report descriptor are required. Reject unknown firmware layouts and recheck the open file descriptor before transmission.
