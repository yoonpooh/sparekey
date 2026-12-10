# Sparekey design

Why Sparekey is built the way it is. Command syntax lives in the [CLI reference](CLI.md),
the agent workflow in the [agent skill](../skills/sparekey/SKILL.md), and exact paths,
codes, and timings in `Sources/`. `scripts/check.sh` keeps the docs honest about them.

## Purpose

Let an AI agent unlock the current user's already logged-in, locked Mac, do its work, and lock it again.

Non-goals: FileVault preboot, logged-out sessions, other users' accounts, password recovery,
remote access, or waking an unreachable Mac.

## Constraints

- **No Apple Developer ID.** Binaries cannot be notarized, so Homebrew builds from source on the user's Mac.
  A notarized cask becomes the preferred channel if a Developer ID is ever obtained.
- **Code identity must be stable.** The Accessibility grant and the Keychain item ACL bind to the helper's
  code signature. An ad-hoc signature changes on every build and would force a re-grant after each upgrade.
- **No Apple team.** The data-protection keychain and `SMAppService` need one, so the helper is a plain CLI
  with a launchd agent and the legacy file-based login keychain. The Homebrew binary is only a client;
  everything that needs a stable identity is a copy that `setup` owns and signs.

## Local signing identity

`setup` signs the stable copy with a self-signed certificate, so rebuilds keep the same designated
requirement and keep their Accessibility grant and Keychain ACL.
[The signing spike](../scripts/spike/README.md) tests that assumption, and setup must still recover from a lost grant.

- Users choose **Allow**, never **Always Allow**, at the signing prompt. A process that can sign silently
  with this key could build a binary the credential ACL trusts and read the password.
  The private key is imported non-extractable with an empty trusted-app list for this reason.
- The login keychain also partitions the item by the creating binary's `cdhash`, so a re-signed helper
  cannot read it. The old helper hands the password to the new copy over an XPC service where both ends
  require the pinned leaf certificate. It answers only while the Mac is unlocked, and the new copy saves the
  password only after OpenDirectory verifies it. This grants nothing beyond what the ACL already trusts.

## Safety invariants

Each of these exists because a failure would cost the user a failed login, a lockout, or their password.

- Verify the console user, Apple-signed `loginwindow`, own-account label, a single secure password field,
  and the Go button before any input. Fail closed on dialogs, user lists, recovery screens, or unknown layouts.
- Submit the password at most once per request. No clipboard, no global typing, no Keychain UI.
- The attempt limiter is persisted, so restarting the helper cannot bypass it.
- An unconfirmed unlock trips a circuit breaker that only a local `sparekey setup` resets.
  A stale saved password must not pile up failed logins.
- No arguments means help. Unlock is always explicit.
- Recovery on a hidden account label or a wake transition may sleep and wake the display or re-poll,
  but never sends mouse or keyboard input, and the strict checks above still apply before any key is sent.
- Only the task that unlocked may relock, with its token. User takeover through the cover, an external lock,
  or the end of the display hold revokes that authority.

## Awake hold

Unlocking does not reset HID idle time, so idle display sleep would relock the Mac minutes into the task.
The helper holds a display-sleep assertion for a bounded time instead. It does not lock on expiry:
an agent that never relocks leaves the Mac to its own display-sleep and password settings afterwards.

## Physical cover

A covered unlock places black panels on every display before the password is read, so the desktop is never
visible to someone at the Mac. Panels are excluded from screen capture and pass mouse input through, so the
agent's screenshots and clicks still work. A separate button lets the person at the Mac take over with
device-owner authentication, which revokes the task's relock authority.

## Lock method

Lock with Control-Command-Q and verify. If that does not lock in time, fall back to the private
`SACLockScreenImmediate` from an Apple-signed framework. Whether the shortcut fails on non-US layouts or
remapped shortcuts is unverified. Display sleep after a lock is reported separately and never retries the lock.
