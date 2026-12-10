# Changelog

All notable changes are documented here. This project follows
[Semantic Versioning](https://semver.org/).

## [Unreleased]

## [2.0.0] - Release candidate

Sparekey 2.0 makes the product recognizable at a glance and the upgrade from 0.3.x predictable. The helper's unlock, lock, credential, socket, rate-limit, circuit-breaker, and relock-authority behavior is unchanged.

- Redesign the cover. The button now reads **Take Control** and a caption says Touch ID or your password is required. Other displays name the button on the main display instead of staying blank. The cover still hides every physical display, stays out of screen capture, stops its title shimmer under Reduce Motion, and needs fresh macOS authentication before it reveals the screen and revokes the task's relock authority.
- Draw the yellow key with its terminal prompt as vector paths, so the cover mark is sharp on every display and the helper no longer embeds a bitmap. The same code renders a square icon, the README and GitHub social banner, and the README cover image. `scripts/render-assets.py --check` in CI fails when those images drift from the code.
- When the CLI and the running helper disagree, as they do right after `brew upgrade`, name both versions and say that `sparekey setup` finishes the upgrade. Doctor shows the same hint.
- Check the running helper's version with a `status` request before sending `unlock` or `probe`. A helper reports its version only after acting, so until now a 0.3.x helper left running after an upgrade could unlock or cover the screen and return a lock token that the new CLI then discarded. `lock` still reaches an older helper so task cleanup can lock.
- `scripts/smoke.py` now refuses a release build, which ignores the test overrides and would reach the installed helper.
- Replace an agent skill that an earlier release installed without asking and without a backup. A skill you edited still asks first and keeps `SKILL.md.bak`. Doctor reports an earlier-release skill separately, and uninstall removes earlier-release skills too.
- Keep the version in one Swift constant. The smoke check fails when the CLI, formula tag, formula test, or changelog disagree.
- Rewrite the READMEs in all five languages around installing, upgrading from 0.3.17, and confirming the result, and update the Homebrew caveats to match.

Upgrade from 0.3.17 with `brew upgrade sparekey`, then run `sparekey setup` and `sparekey doctor` in a local terminal while the Mac is unlocked, and start a new agent conversation.

## [0.3.17] - 2026-12-03

- Wait for a collapsed lock screen to stay collapsed for 1.5 seconds before sending the Return that reveals the password field. Right after a wake, loginwindow hides the field briefly and shows it again on its own; a Return landing just after that was taken as an empty password submission, so macOS recorded a failed login, ignored the real submission that followed, and the unconfirmed unlock tripped the circuit breaker with a correct saved password.

## [0.3.16] - 2026-11-24

- Fix `probe` and `unlock` preparation when macOS exposes a populated login window alongside the empty login window reported in [#9](https://github.com/yoonpooh/sparekey/issues/9). The populated window still requires account and password-field verification.

## [0.3.15] - 2026-11-10

- Distinguish missing helpers, response timeouts, disconnections, and other socket errors in transport and doctor diagnostics. Preserve those errors during setup startup checks and avoid recommending reinstallation or repeating unlock after a timeout/disconnect.
- Suppress SIGPIPE on socket sends even when the peer closes before socket options can be configured.
- Record preparation inspection counts and elapsed monotonic milliseconds without account, screen, credential, or token data. Keep preparation, recovery, and unlock attempt limits unchanged.
- Add a read-only idle polling benchmark and preserve the one-second watcher cadence. One eligible 30-second sample used 14.607 ms of process CPU; other states were excluded, so the measurement does not justify changing lock detection or recovery timing.
- Include regression tests, preparation diagnostics documentation, and reproducible raw polling measurements for PER-6, PER-7, and PER-8.

## [0.3.14] - 2026-11-07

- Reconsider the existing display recovery as soon as a verified account-hidden lock screen becomes available, even when its first Accessibility inspection takes longer than 1.5 seconds. Previously that late observation could miss recovery and end with `field_not_ready`.
- Preserve exact account matching, secure-field validation, preparation deadlines, the single recovery limit, and token-based relocking.
- Add slow-inspection and rejection regression checks, and align the installed-skill smoke check with the current skill wording.

## [0.3.13] - 2026-11-04

- Clarify when native desktop work needs Sparekey and keep browser restrictions separate from Mac lock state.
- Remove redundant status checks and skip unlock when a probe already woke the session.
- Keep the existing unlock safeguards and token-based cleanup. Helper behavior is unchanged.

## [0.3.12] - 2026-11-03

- Run agent-issued Sparekey commands outside the execution sandbox as the logged-in user, without sudo. A blocked local helper socket can report `helper_not_running` even when the helper is healthy.
- Check status outside the sandbox before recommending setup after a sandbox connection failure. Preserve the failed-unlock stop and existing lock authority rules.
- Regenerate the embedded agent skill. Helper lock/unlock behavior is unchanged.

## [0.3.11] - 2026-10-26

- Limit the agent skill's initial lock check and tool-failure check to actual macOS desktop actions that require an unlocked screen. Exclude browser plugin operations, headless browsers, and webpage screenshots that work while locked.
- Regenerate the embedded skill so reinstalling the Codex and Claude Code skills applies the same scope. Helper lock/unlock behavior is unchanged.

## [0.3.10] - 2026-10-26

- Select the login window alongside explicitly empty, nonmodal auxiliary windows with no AX actions. Continue rejecting dialogs and unverified auxiliary windows.
- Fix a regression where a login window with a nonstandard subrole caused `probe` and `unlock` preparation to fail with `login_window_unsupported`. Selected login windows still reject explicit dialog subroles and modal windows.
- Preserve nonempty subrole values verbatim in window-layout diagnostics instead of reporting `other`.

## [0.3.9] - 2026-10-24

- Keep polling when `probe` or `unlock` preparation sees an unsupported loginwindow tree right after waking a sleeping display. loginwindow briefly exposes a transitional tree while it re-raises the lock UI, and preparation used to stop on the first snapshot with `login_window_unsupported`. Preparation still sends no input until the layout verifies, and still fails closed with `login_window_unsupported` when the layout does not verify within the existing 5-second preparation window.
- Name the rejected AX metadata in the error, for example `Unsupported login screen (unexpected AXSystemDialog). No input was sent.` Only roles, subroles, and identifiers are reported.
- Skip the display sleep/wake account recovery until at least one snapshot has a verified layout.
- Keep field lookup and password submission strict: an unsupported layout there is never retried.

## [0.3.8] - 2026-10-19

- Add a subtle left-to-right shimmer to the existing cover title using a masked Core Animation gradient with a 5.5-second cycle. No frame timer or display link is added.
- Respect Reduce Motion at startup and when accessibility display settings change. Stop the animation when the artwork is hidden or detached.
- Preserve cover input passthrough, Unlock Mac authentication, the 60-minute display hold, and existing relock authority.
- Add seven shimmer checks and a standalone offscreen evidence renderer for still frames and 30 fps video frames.

## [0.3.7] - 2026-10-18

- Limit inbound helper request frames to two seconds so a stalled connection cannot hold the serial request loop for twenty seconds or longer. The limit ends before screen operations begin.
- Enforce one monotonic deadline across partial socket reads and interrupted calls. Read into a fixed buffer while preserving newline framing, message size limits, and one request per connection.
- Add eleven real-socket regression checks, including slow partial input, idle clients, fragmented messages, exact size limits, disconnects, and request/reply round trips.

## [0.3.6] - 2026-10-18

- Include the observed loginwindow window count in unsupported-layout errors. A leftover Force Quit Applications dialog can otherwise look like an unsupported lock screen.
- Teach agents to distinguish a failed probe from a failed unlock. After a multi-window probe failure, allow one repair: positively identify the leftover Force Quit Applications dialog from native window metadata, close only that dialog, and rerun probe once before unlocking.
- Keep the single-window requirement, account and field verification, password handling, and failed-unlock stops unchanged. Unknown, authentication, and security dialogs must not be dismissed automatically.

## [0.3.5] - 2026-10-18

- Distinguish a later locked screen from confirmed user takeover in the agent skill. Continue authorized desktop work with a fresh probe, one unlock, verification, and a fresh cleanup token; do not reuse expired tokens or loop unlocks when desktop work cannot resume.
- Allow a new desktop request after the agent's cleanup lock. Keep user stop requests, confirmed takeover, failed unlocks, and `relock_revoked` as stop conditions; explicit user reauthorization can resume access after takeover or revoked authority.
- Add installed-skill regression checks for both Codex and Claude Code. Helper lock/unlock behavior and credential handling are unchanged.

## [0.3.4] - 2026-10-16

- Install Codex and Claude Code as standalone skills using the same file installer. Fresh Codex installs no longer need Codex CLI or marketplace registration.
- Remove and verify previously registered local Sparekey plugins before writing the Codex skill. Preserve unrelated marketplace entries, original plugin sources, recovery backups, and customized skills.
- Check skill files directly in `doctor`, preserving the `codex_skill` JSON key. Remove bundled plugin assets and update all installation documentation.
- Keep lock, unlock, credential, and display behavior unchanged.

## [0.3.3] - 2026-10-12

- Fix the Codex plugin source at `~/.codex/plugins/sparekey`, alongside other personal plugins.
- Migrate existing `~/plugins/sparekey` registrations without changing other marketplace entries or their order. Verify the new installed path/version and activation before moving the legacy source to a unique backup.
- Preserve customized destination packages with the existing confirmation and backup flow. Reject symlinked package trees and restore our marketplace update on failed installation without overwriting concurrent changes.
- Refresh release versions and bundled agent assets. Screen lock, credential, and unlock behavior are unchanged.

## [0.3.2] - 2026-10-12

- Treat a missing or empty FocusedUser account label as temporary preparation state, using the existing bounded wait and single display recovery before stopping. Never accept an unverified account or broaden name matching.
- Distinguish a populated name mismatch (`login_account_mismatch`) from duplicate labels, unsupported element roles, and unreadable labels. Do not expose account names in errors.
- Clarify skill error reporting and that a healthy `doctor` result does not verify the lock screen. Retain fail-closed password checks and the no-retry rule after a failed probe or unlock.
- Require matching 0.3.2 CLI/helper versions and refresh the bundled agent assets.

## [0.3.1] - 2026-10-10

- Turn off the displays after a verified relock and release the display recovery watcher before sleeping. Report unconfirmed display sleep without retrying the lock.
- Replace the cover Lock Mac button with Unlock Mac. Require fresh native macOS authentication, then reveal the screen and revoke the agent task's relock authority; keep the cover on cancellation or stale authentication.
- Restrict the Sparekey skill to actual macOS desktop computer use; exclude headless and DOM/CDP browser automation and webpage screenshots.
- Return a relock token from unlock (and grace-period probe). Require it for task cleanup and revoke it immediately on authenticated cover takeover, system screen-lock notification, or hold expiry. Reject stale and tokenless cleanup requests; explicit manual locking uses `lock --force`.
- Require matching 0.3.1 CLI/helper versions. Regenerate embedded skills and the Codex plugin cache version.

## [0.3.0] - 2026-09-27

- Install a Codex plugin with the existing logo through `setup --skill codex` and `skill install --agent codex`. Verify activation before backing up and removing the old standalone skill; preserve Claude Code's skill installer.
- Report Codex plugin status in `doctor`, remove installed plugins through Codex CLI during uninstall, and embed plugin assets with a content-based cache version.

## [0.2.1] - 2026-09-26

- Place the cover and acquire the display wake hold before any `probe` or covered `unlock` wake, retain both when a grace-period wake unlocks the session, and create a cover before retrying an unexpected display wake. Reset submission tracking per attempt and force an immediate lock action even when display-sleep grace has set the lock flag.

## [0.2.0] - 2026-09-25

- Recover once from an awake login screen that has no account label or password field by cycling display sleep and remote wake before giving up.

- Place a black cover on every physical display before password submission, with a one-click Lock Mac button and an embedded logo. The cover is excluded from screen capture and allows input to reach apps underneath. `unlock --no-cover` skips it.

## [0.1.2] - 2026-09-24

- Keep the saved password across upgrades. Setup has the running helper hand it to the re-signed helper, which re-saves it under its own Keychain partition. Upgrading from 0.1.1 or earlier still asks once.

## [0.1.1] - 2026-09-24

- Retry transient login-screen inspection failures during the existing five-second preparation window, with distinct inspection-limit diagnostics and unchanged security checks.
- Keep the display awake after a confirmed unlock until `sparekey lock`, any other relock, or 60 minutes. Before, idle display sleep could relock the Mac minutes into an agent task because unlocking does not reset the idle timer.

## [0.1.0] - 2026-09-24

First public release.

- Signed per-user helper with verified screen unlock and lock, and a JSON CLI: `unlock`, `lock`, `status`, `probe`, `setup`, `doctor`, `skill install`, `uninstall`.
- Local setup that signs a stable helper copy with a pinned local certificate and the hardened runtime, imports a non-extractable signing key with no pre-trusted apps, and saves the login password in the login Keychain with a helper-only ACL.
- Persistent 30-second attempt limiter and a circuit breaker that stops retries after an unconfirmed unlock.
- Selectable agent skills for Codex and Claude Code. The skill checks the lock before GUI work, unlocks once, and relocks only what it unlocked.
- Step-by-step setup output that hides tool noise unless a step fails, with guided Accessibility setup.
- `doctor` with aligned checks, fix hints, and `statuses` in `--json`. Respects `NO_COLOR` and `TERM=dumb`.
- Homebrew formula that builds from source.
