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

Window placement alone cannot change a game's list of monitors. Outer Wilds
kept a 3840 × 2160 child surface in a smaller X11 window. Start the Steam
client inside Gamescope so each game inherits one display at the client mode.
Keep Gamescope separate from the desktop X server. Use fit scaling for games
that keep a different aspect ratio.

Steam forwards commands to the first client. Close an idle client gracefully
before starting the isolated one. Refuse to replace an active game. Run the
client in a named user unit so ending a stream cannot close a different Steam
client. A network disconnect keeps the game alive. A resumed game keeps its
original display mode until the user quits the application in Moonlight.

Let NetworkManager alone obtain DHCP leases on house-desktop. Prefer Ethernet
when both Ethernet and Wi-Fi serve the LAN. Facter DHCP started a second client,
dhcpcd, which displaced the wired LAN route. Wi-Fi roaming then interrupted the
stream.

Leave pairing data in the user's Sunshine directory. Keep Sunshine on demand.
It inherits the Wayland and control socket names from the ShojiWM session.
