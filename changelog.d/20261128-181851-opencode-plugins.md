type: Added

**OpenCode plugins from their repository, secrets in OpenBao on workhorse.** Every host links the plugins of `sachahjkl/opencode-plugins` at `~/.local/share/opencode/nix-extensions/plugins`. On workhorse, the secrets plugin stores secrets in OpenBao; the workstations get `secret-tool` for their keyring.
