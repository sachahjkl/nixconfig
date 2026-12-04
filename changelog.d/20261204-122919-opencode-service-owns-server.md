type: Fixed

**`systemctl --user restart opencode` always restarts the OpenCode server.** After an OpenCode update, a client could replace the server outside the service: the service then looked stopped, and nothing restarted the server if it crashed. A start or a restart of the service now stops that server and runs its own.
