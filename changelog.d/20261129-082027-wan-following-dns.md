type: Added

**DNS follows the WAN address.** The reconciler reads the public address of the house at each sync, so a change of ISP address reaches `sacha.house` and `froment.software` within five minutes without a rebuild. It runs on a timer on the homelab.
