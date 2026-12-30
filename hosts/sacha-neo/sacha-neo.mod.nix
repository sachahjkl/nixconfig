{
  inputs,
  self,
  ...
}: {
  flake.darwinConfigurations.sacha-neo = inputs.nix-darwin.lib.darwinSystem {
    modules = [
      inputs.determinate.darwinModules.default
      ./configuration.nix
      self.darwinModules.packages
      self.darwinModules.fish
      self.darwinModules.tailscale
      self.darwinModules.ssh
      self.darwinModules.keepassSync
      self.darwinModules.keepassBrowser
      self.darwinModules.rex
      self.darwinModules.desktop
      self.darwinModules.hex
      self.darwinModules.opencode
      {
        system.configurationRevision = self.rev or self.dirtyRev or null;
        users.users.sacha.openssh.authorizedKeys.keys = self.keys-admin;
      }
    ];
  };
}
