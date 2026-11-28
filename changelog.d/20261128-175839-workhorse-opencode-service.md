type: Changed

**One OpenCode server on workhorse, with your password.** workhorse runs your OpenCode service (`serve --service`) at boot, with the password kept in SOPS. The terminal clients of workhorse and `https://workhorse.panthera-python.ts.net` reach the same server.
