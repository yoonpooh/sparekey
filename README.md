![Sparekey lets your AI agent unlock your Mac, do the work, and lock it again](docs/assets/banner.png)

Sparekey is a macOS CLI that lets an AI agent unlock your own logged-in Mac, hide the screen while it works, and lock the Mac again when the task ends.

English · [한국어](README.ko.md) · [日本語](README.ja.md) · [简体中文](README.zh-CN.md) · [Español](README.es.md)

## How it works

1. The agent runs `sparekey unlock`. A signed helper running as you verifies the lock screen, enters the password saved in your login Keychain, and covers your displays.
2. The agent works under the cover. Its screenshots see the desktop; anyone at the Mac sees the cover.
3. The agent runs `sparekey lock` with the token from its unlock. If you come back first, choose **Take Control** and confirm with Touch ID or your password. The screen returns to you and the agent can no longer relock the Mac.

![The Sparekey cover while an agent works](docs/assets/cover.png)

## Requirements

- macOS 13 or later, with your own account already logged in. Sparekey cannot unlock FileVault at startup, log anyone in, or unlock another account.
- Xcode Command Line Tools with Swift 5.9 or later. Homebrew builds Sparekey from source.
- A local terminal on the unlocked Mac for setup. Run it as your regular user, without `sudo`.

## Install

```sh
brew install yoonpooh/tap/sparekey
sparekey setup
sparekey doctor
```

Setup signs a helper copy, saves your login password in your login Keychain, starts a per-user LaunchAgent, and asks which agent skills to install. Pass `--skill codex`, `--skill claude`, `--skill claude,codex`, or `--no-skill` to skip the question.
Type the password only at setup's hidden prompts. If macOS asks to use the signing key, choose **Allow**, not **Always Allow**. When setup asks, turn on the helper under System Settings > Privacy & Security > Accessibility.

`sparekey doctor` ends with `All checks passed.` when the agent can use Sparekey. Start a new agent conversation so it loads the skill.

To build from source instead, run `swift build -c release` in a clone of this repository, then `.build/release/sparekey setup`. Setup installs the helper at `~/Library/Application Support/sparekey/bin/sparekey`; link it into a directory on your `PATH` to run `sparekey` by name.

## Upgrade from 0.3.17

```sh
brew upgrade sparekey
sparekey setup
sparekey doctor
sparekey --version
```

Until you run setup, commands fail with `helper_version_mismatch` because the background helper is still 0.3.17. Setup replaces it, signed with the same identity as before; if you first set up with `--identity NAME`, pass that option again.
When the helper can still read your saved password, setup keeps it without asking. If setup shows Accessibility as not enabled, follow its prompt.
Skills that 0.3.17 installed update without a question. A skill you edited asks first and keeps `SKILL.md.bak`.
The upgrade is done when doctor ends with `All checks passed.` and the version reads `sparekey 2.0.0`. Start a new agent conversation afterwards.

## Use

The installed skill tells the agent when to unlock and how to clean up. To run it by hand on a locked Mac:

```sh
sparekey probe --json
sparekey unlock --json
sparekey lock --lock-token "$TASK_LOCK_TOKEN" --json
```

`probe` wakes the display and checks the login field without touching the password. A successful `unlock` returns a `lockToken`; keep it private and pass it to `lock` when the task ends. If `probe` already returns `state: "unlocked"` with a token, skip `unlock`.
`TASK_LOCK_TOKEN` is a placeholder for that token, not a setting. Do not relock a Mac you found unlocked, never use `--force` for task cleanup, and on `relock_revoked` leave the Mac as it is.

The [CLI reference](docs/CLI.md) lists every command, option, JSON field, and exit code. Options replace a configuration file: `unlock --no-cover` skips the cover once, `setup --reset-password` replaces the saved password, and `sparekey skill install --agent codex` adds a skill later.

## Safety

Read the [security policy](SECURITY.md) before installing.

- Any process running as you can ask the helper to unlock, so use Sparekey only on a trusted personal account. It listens on a private local socket, never the network.
- The helper checks the console session, Apple-signed `loginwindow`, account name, and secure password field before it reads the password, and submits at most once per attempt. A 30-second limiter and a circuit breaker stop repeated attempts.
- The cover hides your displays but is not a lock; someone at the Mac can still type blindly. Tokens also end when the 60-minute display hold ends, the Mac locks, or the helper restarts.
- Never put your login password in chat, command arguments, or environment variables, and keep lock tokens out of logs.

## Troubleshooting

Start with `sparekey doctor`. It checks the installation and permissions, not whether the current lock screen can be unlocked.

| Code | What to do |
| --- | --- |
| `not_set_up`, `helper_not_running`, `helper_version_mismatch` | Run `sparekey setup` in a local terminal. |
| `accessibility_missing` | Turn on the helper under Privacy & Security > Accessibility. If it is already on, remove it, add it again, and rerun setup. |
| `credential_unavailable` | Rerun setup locally and enter the password if asked. |
| `breaker_tripped`, `unlock_not_confirmed` | Stop. If your password changed, run `sparekey setup --reset-password` locally. |
| `rate_limited` | Wait 30 seconds. Do not retry in a loop. |
| `login_account_mismatch`, `login_window_unsupported`, `field_not_ready` | Stop and read the error. Nothing is typed into an unverified field. |
| `relock_revoked` | You took control. Leave the Mac as it is. |
| `display_sleep_not_confirmed` | The Mac may already be locked. Check `sparekey status` before doing anything else. |

The [agent skill](skills/sparekey/SKILL.md) covers the narrow dialog recovery the agent may try. A failed probe never submits a password.

## Uninstall

Run `sparekey uninstall` in a local terminal, then `brew uninstall sparekey`. Uninstall removes the helper, saved password, LaunchAgent, runtime files, and skills Sparekey installed. It keeps the signing identity, the Accessibility entry, and skills you edited.

## Development

```sh
scripts/check.sh
python3 scripts/render-assets.py
```

`scripts/check.sh` runs every CI check without touching the installed helper or the lock state. Rerun `scripts/render-assets.py` after changing the key mark, cover, or banner; it redraws the images in `docs/assets` from the same code the helper uses. The [shimmer renderer](scripts/render-shimmer/README.md) samples the cover animation offscreen. The [signing spike](scripts/spike/README.md) changes local Keychain and LaunchAgent state, so run it only on purpose.

See the [changelog](CHANGELOG.md) for release history. The lock-screen approach was informed by [Cindy](https://github.com/makecindy/cindy); Sparekey is an independent implementation.

## License

[MIT](LICENSE), copyright yoonpooh.
