type: Fixed

**`systemctl --user` works in Rex terminals.** The Rex server gives its terminals (ardoise) the account's runtime folder instead of its own, so `systemctl --user` and the Moshi CLI reach the user manager. It applies after the next restart of the Rex server.
