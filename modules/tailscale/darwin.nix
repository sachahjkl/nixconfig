{
  config,
  pkgs,
  ...
}: let
  cli = "${config.services.tailscale.package}/bin/tailscale";
  menu = pkgs.runCommandCC "tailscale-menu" {} ''
    mkdir -p "$out/bin"
    $CC -fobjc-arc -Wall -O2 -framework Cocoa -DCLI='"${cli}"' \
      ${./tailscale-menu.m} -o "$out/bin/tailscale-menu"
  '';
in {
  launchd.user.agents.tailscale-menu.serviceConfig = {
    ProgramArguments = ["${menu}/bin/tailscale-menu"];
    RunAtLoad = true;
    KeepAlive = {SuccessfulExit = false;};
  };
}
