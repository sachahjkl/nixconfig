# Moonlight on house-desktop

The host selects one ShojiWM output, `MOONLIGHT-1`, and sets its window rules.
The compositor accepts any valid name. Other applications can hold independent
outputs at the same time. The control socket holds the output open.
An application can outlive a network
connection, so application preparation and undo commands cannot own the output.
On resume the new connection supplies its own mode. Only one client can own it.
At startup Sunshine briefly leases the display to check encoder support before
it advertises codecs to clients. It releases that lease before serving requests.

KMS sees physical connectors. Sunshine's stock Wayland backend requires
wlr-export-dmabuf. ShojiWM instead renders the scene into a screencopy buffer.
Use that protocol and upload the pixels for NVENC. The extra memory copy costs
bandwidth. If capture fails, never substitute another display. If the driver
cannot start NVENC, report the failure instead of encoding games on the CPU.

Keep the desktop and Steam entries. The old low-resolution entry ran xrandr
on a physical connector. Both entries now take their mode from Moonlight.
Leave pairing data in the user's Sunshine directory. Keep Sunshine on demand.
It inherits the Wayland and control socket names from the ShojiWM session.
