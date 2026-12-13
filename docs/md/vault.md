# Emergency vault access

The public hostname must work without the tailnet. Authenticate one owner with a dedicated password or a user-verified passkey.
Only the local administrator can initialize the password. There is no public signup or password reset.
Enrollment requires a fresh password check. Bind WebAuthn to the exact vault origin, separate from the main site.
Return the encrypted snapshot in the successful login response. Do not issue a reusable cookie or download link.
Keep one-use challenges in memory for two minutes and limit password verification work.

A local publisher replaces a single encrypted snapshot in volatile storage on each file change.
The web process cannot browse the source directory. There is no upload or merge operation.
The owner needs the original master password even after site authentication.

Run the reader in a dedicated browser worker. Keep the master password and decrypted entries off the server.
Send only search results and the selected entry to the view. Destroy the worker on lock and page exit.
No browser database, service worker, analytics or remote assets. An untrusted client or compromised origin can still capture unlocked data.
