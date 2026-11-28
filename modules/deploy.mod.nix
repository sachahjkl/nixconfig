{
  inputs,
  self,
  ...
}: {
  flake = {
    nixosModules.deployUser = {
      users.users.deploy = {
        isNormalUser = true;
        description = "Deploy user";
        extraGroups = ["wheel"];
        openssh.authorizedKeys.keys = self.keys-admin;
      };
    };

    deploy.nodes = {
      homelab = {
        hostname = "homelab";
        sshUser = "deploy";

        profiles.system = {
          user = "root";
          path = inputs.deploy-rs.lib.x86_64-linux.activate.nixos self.nixosConfigurations.homelab;
        };
      };

      workhorse = {
        hostname = "workhorse.sacha.house";
        sshUser = "deploy";

        profiles.system = {
          user = "root";
          path = inputs.deploy-rs.lib.x86_64-linux.activate.nixos self.nixosConfigurations.workhorse;
        };
      };
    };
  };

  perSystem = {pkgs, ...}: {
    packages.deploy-rs = pkgs.deploy-rs;

    apps.deploy = {
      type = "app";
      program = "${pkgs.deploy-rs}/bin/deploy";
    };

    checks =
      if pkgs.stdenv.isLinux
      then inputs.deploy-rs.lib.${pkgs.stdenv.hostPlatform.system}.deployChecks self.deploy
      else {};
  };
}
