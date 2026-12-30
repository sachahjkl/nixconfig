{lib, ...}: let
  domain = "com.brave.Browser.origin";
  settings = {
    SUEnableAutomaticChecks = false;
    SUAutomaticallyUpdate = false;
  };
  identifier = "house.sacha.nixconfig.brave-updates";
in {
  system.defaults.CustomUserPreferences.${domain} = settings;

  # Brave writes its defaults again at startup. macOS requires user approval
  # for the profile that keeps these preferences in effect.
  environment.etc."brave-origin.mobileconfig".text = lib.generators.toPlist {} {
    PayloadType = "Configuration";
    PayloadVersion = 1;
    PayloadScope = "User";
    PayloadIdentifier = identifier;
    PayloadUUID = "25A9D4D5-56E9-47EA-A9B7-7319F3676AAF";
    PayloadDisplayName = "Brave Origin — Nix";
    PayloadDescription = "Nix manages Brave Origin updates. Disable Sparkle update checks and automatic downloads for this user.";
    PayloadContent = [
      (settings
        // {
          PayloadType = domain;
          PayloadVersion = 1;
          PayloadIdentifier = "${identifier}.sparkle";
          PayloadUUID = "7D52961D-3052-4ED0-8061-0C8310DA22B3";
          PayloadDisplayName = "Brave Origin Sparkle";
        })
    ];
  };
}
