---
name: sparekey
description: Use when a task requires actual macOS desktop computer use, including native CUA app/window interaction, desktop input, or capture of the Mac screen, and when computer use reports the Mac is locked before such work. Checks the lock state, unlocks if authorized, and relocks when done. Do not use for browser-only operations, DOM/CDP, webpage screenshots, APIs, CLIs, or connectors.
---

# Sparekey

Run `sparekey` from PATH. If it is missing, use `~/Library/Application Support/sparekey/bin/sparekey`.

## Execution environment

Run as the current logged-in user, without `sudo`. If an execution sandbox can block the local helper socket, run Sparekey outside it using the available approval flow. If outside-sandbox execution is unavailable or denied, stop and report it. Check `sparekey status --json` outside the sandbox before diagnosing `helper_not_running`. Do not repeat a failed unlock merely to change execution context.

## Scope: actual desktop access only

Headless agent-browser and Playwright, DOM/CDP operations (even with a visible browser), and browser-rendered webpage screenshots do not require Sparekey. Browser login failures, timeouts, missing DOM elements, or disabled browser use do not justify checking or unlocking the Mac. A computer-use inventory may report both a locked Mac and disabled browser use; they are separate conditions. Unlocking the Mac does not enable browser use. If no permitted route requires actual desktop access, do not unlock. Only apply this skill when switching to actual macOS desktop computer use. Use `status` for an explicit Sparekey status request without unlocking.

## 1. Check first

Before the first actual macOS desktop GUI action that requires an unlocked screen, including native CUA app interaction, run `sparekey status --json`. Do this when a computer-use tool reports the Mac is locked and the task still needs actual desktop access. Record `initial_state` and set `lock_token = null`. Never infer relock authority from the current lock state.

If the Mac appears to have locked during desktop work, check its status before continuing. A browser-only failure does not justify checking or unlocking it.

If `state` is `unlocked`, continue the task. This task did not unlock it.

## 2. Unlock when needed

A user request for a task that needs actual macOS desktop computer use authorizes unlocking for that task. Do not unlock if the user said to leave the Mac locked or asked only for status.

When `state` is `locked`:

1. Run `sparekey probe --json`. If it returns `state: "unlocked"`, save its `lockToken` and continue.
2. Otherwise, if the probe succeeded and reports `locked`, run `sparekey unlock --json` once. Require `ok: true` and `state: "unlocked"`, and save its `lockToken`.
3. Continue the task. If no token was returned, do not relock at completion.

For a covered unlock, the helper places a black cover beneath the lock screen before password submission, so it is already in place when the lock screen dismisses. It is intentionally invisible in screenshots, and clicks and typing still reach the apps underneath. The helper keeps the display awake until `sparekey lock` or 60 minutes, whichever comes first, so idle display sleep does not relock the Mac mid-task.

A later locked state alone is not evidence of user takeover. If desktop work is still authorized, there is no evidence of user takeover or a request to stay locked, and no earlier failed unlock or `relock_revoked` stop applies, discard the previous lock token and repeat the steps above once for this lock, then continue the task. This also applies to a new desktop request after the agent's own cleanup lock. Do not loop unlock attempts if the Mac locks again before desktop work can resume. If the user took control through the cover's Take Control button or otherwise explicitly stopped desktop access, leave the Mac as it is unless the user explicitly authorizes resuming desktop work.

Never retry a failed unlock, type a password through UI automation, ask for the password in chat, or restart the helper to get around its limits.

## 3. Relock when done

If this task received a `lockToken`, run `sparekey lock --lock-token TOKEN --json` after the last GUI action and before the final response, including failure or abandonment. Never use a token from another task, and never fall back to tokenless `lock` or `lock --force`. Tokenless lock is rejected; `lock --force` is only for an explicit user request to lock the Mac, never task cleanup. The helper invalidates authority when the user authenticates through the cover's Take Control button, an external screen lock is observed, or the display hold ends. A subsequent manual unlock does not restore it. If `error.code` is `relock_revoked`, leave the Mac as it is and do not retry, unlock, or obtain another token unless the user explicitly authorizes resuming desktop work. A successful lock also turns off the displays. If `error.code` is `display_sleep_not_confirmed`, the Mac may already be locked; check status and report that display sleep was not confirmed without retrying the lock. A successful lock response confirms the locked state.

Do not relock when the Mac was already unlocked at the start, the user asked to keep it unlocked, a request was only to unlock, or another known task is still using the screen.

## Errors

If a command fails, report its `error.code` and follow the guidance below. A probe failure can be inspected without retrying an unlock. A failed probe is not a failed unlock: report which command failed and do not claim a password was submitted when only probe ran.

- `helper_timeout`, `helper_disconnected`, `helper_connection_failed`: check `sparekey status --json` and report the distinct error. A timed-out operation may still be running. Do not rerun unlock or recommend setup based only on these errors.
- `not_set_up`, `helper_not_running`, `helper_version_mismatch`, `accessibility_missing`, `credential_unavailable`: ask the user to run `sparekey doctor`, then `sparekey setup` in a local terminal. Never run setup yourself.
- `breaker_tripped`, `unlock_not_confirmed`: the saved password may be wrong. Ask the user to run `sparekey setup --reset-password` locally.
- `rate_limited`: an attempt ran in the last 30 seconds. Check status instead of retrying.
- `login_account_mismatch`: a populated account label did not exactly match the current user's short or full name. Ask the user to check the selected account on the Mac. This is a label mismatch, not proof that the active session changed.
- `login_window_unsupported`: the lock screen could not be safely verified. Report the specific `error.message`; do not call it an account mismatch unless the message says so. Multiple windows alone do not identify a Force Quit dialog. Follow the bounded inspection below only for a multiple-window probe failure with no earlier failed unlock. For other layout failures or after a failed unlock, stop without repair.
- `field_not_ready`: the helper already waited within its bounded preparation period and may have tried one display sleep/wake recovery. The account label or password field is still not ready. Report what could not be verified; do not claim that another account is selected. Ask the user to check the Mac. Do not rerun probe or unlock to bypass this stop.

`doctor` checks installation, permissions, and helper health. A successful doctor does not verify the lock-screen account or prove that unlock will succeed.

### Inspect a multiple-window probe failure

The helper selects one login window and can ignore explicitly empty, nonmodal auxiliary windows with no AX actions. It also accepts a pair of nonmodal `AXUnknown` login windows when one has children and the other has zero children and exactly one AX action. The populated window still requires account and password-field verification. Other windows remain a layout failure. The error includes bounded window role, subrole, login-identifier classification, modal flag, child count, and action count. `unknown` means an attribute was unavailable. These diagnostics do not read window titles, account labels, process lists, or password values. The helper never closes windows. Its display recovery does not dismiss dialogs.

With native CUA on macOS, inspect the loginwindow app directly, even while locked:

```javascript
let loginwindow = await cua.getApp("com.apple.loginwindow");
```

This returns the app's current AX state. Use `loginwindow.getAXState()` after an action to refresh it. Do not call `cua.listWindows()` on macOS. That API is available only on Linux and Windows. CLI diagnostic window numbers are not CUA element indices.

If exactly one leftover Force Quit Applications dialog is positively identified by its system-dialog role, localized title, and process list, close only that dialog using its standard close button. Use `loginwindow.click(index)` with the close button's index from the current AX state, then refresh the AX state. Never use Escape, a global shortcut, or a guessed index to dismiss a window. Never terminate an application or dismiss an authentication or security dialog, change accounts, or bypass account/field checks.

If the second window, its identity, or its standard close button is absent from the available AX state, stop and ask the user to check the Mac. Do not infer its identity from an older incident, window count, or an empty title. Do not launch another app or retry unavailable APIs to find it.

After the identified dialog is confirmed closed, rerun `sparekey probe --json` once. Require `ok: true` before continuing. If probe returned `state: "unlocked"`, retain its token and skip unlock. If the repaired probe still fails, stop. Never retry a failed unlock to obtain new diagnostics.

Sparekey cannot help with FileVault startup, logged-out sessions, other accounts, or a sleeping Mac that is unreachable.
