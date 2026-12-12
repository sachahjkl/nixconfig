{
  writeShellApplication,
  bitwarden-cli,
  jq,
}:
writeShellApplication {
  name = "bw-browse";
  runtimeInputs = [bitwarden-cli jq];
  text = ''
    set +x
    unset BW_SESSION
    case "$*" in
      ulys) profile=perso; origin=https://account.ulys.com ;;
      expensya) profile=catamania; origin=https://expense.medius.com ;;
      *) echo 'Usage: bw-browse ulys|expensya' >&2; exit 2 ;;
    esac

    browse="$HOME/.local/bin/browse"
    [[ -x "$browse" ]] || { echo "Missing $browse" >&2; exit 1; }
    [[ -t 0 ]] || { echo "Run this command in a terminal." >&2; exit 1; }
    echo "Copy a username and password from $profile to browse for $origin."
    read -r -p "Bitwarden item ID: " id
    [[ $id =~ ^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$ ]] || {
      echo "Expected a Bitwarden item UUID." >&2
      exit 1
    }

    export BITWARDENCLI_APPDATA_DIR="$HOME/.config/Bitwarden CLI/$profile"
    bw login --check --quiet || { echo "Run bw-$profile login first." >&2; exit 1; }
    key=$(bw unlock --raw)
    lock() {
      BW_SESSION="$key" bw lock --quiet
      unset key
    }
    trap lock EXIT
    BW_SESSION="$key" bw sync --quiet
    login=$(BW_SESSION="$key" bw get item "$id" --nointeraction |
      jq -ce --arg id "$id" --arg origin "$origin" '
        select(.id == $id and .type == 1 and .deletedDate == null and .reprompt == 0)
        | .login
        | select(any(.uris[]?.uri | strings; . == $origin or startswith($origin + "/")))
        | select([.username, .password] | all(type == "string" and length > 0))
        | {username, password}
      ') || {
        echo "Check the item ID, login fields, reprompt setting and URL ($origin)." >&2
        exit 1
      }
    lock
    trap - EXIT

    for field in username password; do
      jq -ej --arg field "$field" '.[$field]' <<< "$login" |
        "$browse" secrets add "$1-$field" --origin "$origin"
    done
  '';
}
