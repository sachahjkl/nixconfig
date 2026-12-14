_: {
  flake.nixosModules.ivoireSongbook = {
    users.groups.ivoire-songbook = {};
    users.users.ivoire-songbook = {
      isSystemUser = true;
      group = "ivoire-songbook";
    };
    systemd.tmpfiles.rules = [
      "d /data/ivoire-songbook 0755 root root -"
      "d /data/ivoire-songbook/state 0700 ivoire-songbook ivoire-songbook -"
    ];
    systemd.services.ivoire-songbook = {
      description = "Ivoire public Songbook";
      wantedBy = ["multi-user.target"];
      after = ["network.target"];
      unitConfig.ConditionFileIsExecutable = "/data/ivoire-songbook/server";
      environment = {
        IVOIRE_LISTEN = "127.0.0.1:8744";
        IVOIRE_TRUSTED_PROXY = "127.0.0.1";
        IVOIRE_ORIGIN = "https://songbook.froment.software";
        IVOIRE_DATA = "/data/ivoire-songbook/data";
        IVOIRE_DB = "/data/ivoire-songbook/state/songbook.db";
        IVOIRE_EMAIL_TOKEN_FILE = "/run/secrets/ivoire-email-token";
        CLOUDFLARE_ACCOUNT_ID = "42ac314804f54268aff59de9f030fe33";
      };
      serviceConfig = {
        ExecStart = "/data/ivoire-songbook/server";
        User = "ivoire-songbook";
        ReadWritePaths = ["/data/ivoire-songbook/state"];
        UMask = "0077";
        Restart = "on-failure";
        RestartSec = 5;
        ProtectSystem = "strict";
        ProtectHome = true;
        PrivateTmp = true;
        PrivateDevices = true;
        NoNewPrivileges = true;
        ProtectKernelTunables = true;
        ProtectKernelModules = true;
        ProtectControlGroups = true;
        CapabilityBoundingSet = "";
      };
    };
  };
}
