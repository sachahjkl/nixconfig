{pkgs, ...}: let
  bar = "${pkgs.sketchybar}/bin/sketchybar";
  aero = "${pkgs.aerospace}/bin/aerospace";
  refresh = pkgs.writeShellScript "workspace-indicators" ''
    focused=$(${aero} list-workspaces --focused) || exit 0
    occupied=$(${aero} list-workspaces --monitor all --empty no) || exit 0
    args=()
    for n in {1..9}; do
      args+=(--set "workspace.$n")
      if [[ $n == "$focused" ]]; then
        args+=(drawing=on label.color=0xffffffff background.color=0xff285577 background.border_color=0xff4c7899)
      elif [[ $occupied == *"$n"* ]]; then
        args+=(drawing=on label.color=0xff888888 background.color=0xff222222 background.border_color=0xff333333)
      else
        args+=(drawing=off)
      fi
    done
    ${bar} "''${args[@]}"
  '';
  status = pkgs.writeShellScript "desktop-status" ''
    battery=$(/usr/bin/pmset -g batt | /usr/bin/awk -F ';' '/%/ {sub(/^.*\t/, "", $1); print $1}')
    load=$(/usr/sbin/sysctl -n vm.loadavg | /usr/bin/awk '{print $2}')
    disk=$(/bin/df -h /System/Volumes/Data | /usr/bin/awk 'NR==2 {print $4}')
    ${bar} --set status label="$disk | BAT $battery | $load | $(/bin/date '+%Y-%m-%d %H:%M')"
  '';
in {
  services.aerospace.settings.exec-on-workspace-change = [bar "--trigger" "workspace_change"];
  services.sketchybar = {
    enable = true;
    config = ''
      #!${pkgs.runtimeShell}
      ${bar} --bar position=bottom height=22 color=0xff000000 padding_left=0 padding_right=5 \
        --default icon.drawing=off label.font="Menlo:Regular:12.0" label.color=0xffffffff \
        --add event workspace_change
      for n in {1..9}; do
        ${bar} --add item "workspace.$n" left --set "workspace.$n" label="$n" \
          drawing=off label.padding_left=6 label.padding_right=6 padding_right=1 \
          background.drawing=on background.height=20 background.border_width=1 \
          click_script="${aero} workspace $n"
      done
      ${bar} --add item status right --set status update_freq=10 script=${status} \
        --add item watcher left --set watcher width=0 update_freq=10 script=${refresh} \
        --subscribe watcher workspace_change front_app_switched space_change system_woke
      ${bar} --update
    '';
  };
}
