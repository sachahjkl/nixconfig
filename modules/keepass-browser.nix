{pkgs}: let
  name = "org.keepassxc.keepassxc_browser.json";
  directory = "BraveSoftware/Brave-Origin/NativeMessagingHosts";
in {
  inherit name directory;
  source = "${pkgs.keepassxc}/etc/chromium/native-messaging-hosts/${name}";
  initialSettings = pkgs.writeText "keepassxc.ini" ''
    [Browser]
    Enabled=true
    UpdateBinaryPath=false
  '';
}
