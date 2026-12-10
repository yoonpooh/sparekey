# Security policy

Sparekey stores your Mac login password in your login Keychain and submits it
to the lock screen on request. Please report vulnerabilities privately.

## Reporting

Use GitHub's private vulnerability reporting on this repository
(Security → Report a vulnerability). Do not open a public issue.

Include the macOS version, the Sparekey version, and reproduction steps. Never
include a real password.

## Trust boundary

- Any process running as your user can ask the helper to unlock. Sparekey is
  for a trusted personal account, not protection from malware already running
  as you.
- Before a covered unlock submits the password, Sparekey places a black cover beneath the lock screen; it hides the physical screen when the lock screen dismisses. The cover is not a lock: someone at the Mac can still interact blindly. The Take Control button requires fresh macOS device-owner authentication before revealing the screen, and revokes the agent task's relock authority. Sparekey does not receive the password entered in that system dialog. `unlock --no-cover` leaves the screen visible.
- The password briefly exists in helper memory. Full zeroization of Swift and
  CoreFoundation copies cannot be guaranteed.
- The helper listens only on a user-private Unix socket, never on the network.

## Supported versions

Only the latest release receives fixes.
