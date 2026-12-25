---
name: onionnote-quality-gate
description: >-
  Run OnionNote's pre-commit checks, ArkTS build/unit-test verification,
  multi-emulator layout verification, and regression-prevention checklists
  before committing changes or preparing releases.
---

# OnionNote Quality & Verification Gate

Use this skill before committing code, cutting a release, or signing off on changes touching WebDAV sync, ArkUI sheets/headers, Markdown/WYSIWYG editing, or AGC Store compliance in OnionNote.

## 1. Automated Pre-Commit Guard

Run the workspace guard script first (zero external dependencies):

```powershell
powershell -ExecutionPolicy Bypass -File scripts/audit-guard.ps1
```

For staged-only diff scanning right before `git commit`:

```powershell
powershell -ExecutionPolicy Bypass -File scripts/audit-guard.ps1 -StagedOnly
```

All `[FAIL]` items (dirty `BuildProfile.ets`, sensitive credentials/local paths, broken `string.json`) must be fixed before proceeding. Review `[WARN]` advisories to ensure new changes do not add orphaned strings, unbudgeted modal sheets, or unused media files.

## 2. Static Check, Authoritative Build, and Unit Tests

1. Run static ArkTS check on modified `.ets` files:
   ```powershell
   devecocli check arkts <modified .ets files>
   ```
   (Treat `Unknown resource name` only on pre-existing `products/default` `startIcon` / `app.string.*` false positives as known warnings; shared `app.media.*` icons belong in `common/src/main/resources/base/media/`.)
2. Run the authoritative build (must exit `0`):
   ```powershell
   devecocli build
   ```
3. Run all three unit test suites and verify `Failure: 0, Error: 0` in each `test_result.txt`:
   ```powershell
   $env:DEVECO_SDK_HOME="C:\Program Files\Huawei\DevEco Studio\sdk"
   & "C:\Program Files\Huawei\DevEco Studio\tools\node\node.exe" "C:\Program Files\Huawei\DevEco Studio\tools\hvigor\bin\hvigorw.js" --mode module -p module=vault@default test --no-daemon
   & "C:\Program Files\Huawei\DevEco Studio\tools\node\node.exe" "C:\Program Files\Huawei\DevEco Studio\tools\hvigor\bin\hvigorw.js" --mode module -p module=default@default test --no-daemon
   & "C:\Program Files\Huawei\DevEco Studio\tools\node\node.exe" "C:\Program Files\Huawei\DevEco Studio\tools\hvigor\bin\hvigorw.js" --mode module -p module=markdown@default test --no-daemon
   ```
4. **Always** revert generated `BuildProfile.ets` changes after building/testing:
   ```powershell
   git checkout -- common/BuildProfile.ets features/domain/BuildProfile.ets features/markdown/BuildProfile.ets features/sync/BuildProfile.ets features/vault/BuildProfile.ets
   ```

## 3. Multi-Emulator Verification Protocol

1. List running emulators (`devecocli emulator list`). Remember serial ports (`5555`/`5557`/`5559`/`5561`) can swap across restarts.
2. **Verify package freshness before testing UI**: check `hdc -t <dev> shell bm dump -n com.mrsong.onionnote` (`installTime`) and install `products\default\build\default\outputs\default\default-default-signed.hap` with `hdc -t <dev> install -r` so old cached HAPs never cause false A/B results.
3. Launch with `hdc -t <dev> shell aa start -a DefaultAbility -b com.mrsong.onionnote` (never `EntryAbility`).
4. For **any modal sheet or text-input UI**: verify on Mate 90 Pro **both without keyboard and with soft keyboard open** (and inline sub-forms expanded) using screenshots + a11y layout bounds to confirm `0px` overflow outside rounded card bounds.
5. Verify layout geometry across narrow phone, 2in1 immersive free-window (`Split`), and tablet viewports.

## 4. Domain Regression Checklists

- **System-Component-First & API Precheck (2026-12-10 retro)**: Before building any new overlay/menu/dialog, prefer `.bindSheet()` / `.bindContextMenu()` / `promptAction.openCustomDialog` / HDS components; run `devecocli docs search <component>` + FAQ precheck (binding timing, anchor behavior, keyboard interaction) and record the conclusion in `doc/DEVELOPMENT.md`. Never discover component semantics during verification. Do not introduce a new mechanism/signal/abstraction for its first consumer (rule of three; see `WorkspaceLaunchSignal` post-mortem).
- **God-File Ratchet**: `DesignIndex.ets` is at its hard cap (4882 lines, audit-guard FAIL if exceeded). New features must extract child component files, never grow this file.
- **Sync & Multi-Vault**: Verify per-vault isolation (`vaultId`), synchronous lock + config snapshot before first `await`, `shouldCancel` propagation on switch/delete, and untrusted boundary enforcement (`SyncLimits`, `assertMultistatusPayload`).
- **ArkUI Modals, Headers & Lists**: Verify `Scroll` inside percentage-capped cards uses `.onAreaChange` `scrollMaxHeightVp()` (never bare `flexShrink(1)` or fixed `maxHeight`), headers wrap titles in `Stack.layoutWeight(1).clip(true)` with `.flexShrink(0)` actions, and mutable `ForEach` keys carry identity + revision.
- **Cross-Form-Factor Walkthrough**: New entries/overlays must be exercised from every entry point (home + workspace + more) and on narrow-screen form factors before sign-off (template center once stranded the narrow-screen empty workspace in a dead end).
- **Terminology Single-Source**: User-facing wording is unified (e.g. 收藏, never 书签, in `string.json`); when renaming terms, grep the whole repo and sync strings, segment labels, README, and docs.
- **Session Notes**: A day with source commits must end with a dated "近期变更" section appended to `doc/DEVELOPMENT.md` (audit-guard warns when stale).
- **Task Doc-First (2026-12-11)**: Non-trivial tasks (multi-file, architectural, or multi-session) must have a live entry in `doc/TASKS.md` (goal/scope/steps/status/latest progress) created **before** work starts and updated as steps complete. A crashed or interrupted session must be resumable from that entry alone; never silently abandon an in-progress entry.
- **Dead Code Hygiene**: Removing or hiding a UI feature requires removing its backing background queries, timers, and orphaned strings in the same commit.
- **Fact Single-Source in Code (2026-12-12 retro)**: One semantic judgment = one implementation across parse/render/edit sides (the OOM root cause was two drifting "list indent" definitions). Before adding any string→semantics predicate, grep for an existing implementation and reuse it; never write a second copy to "align" later.
- **Adversarial Corpus for Untrusted Inputs (2026-12-12 retro)**: Parser / sync XML / import-export boundaries must keep the seeded pseudo-random Unicode corpus regression (`parsesSeededAdversarialCorpusWithoutHangOrThrow`) plus the loop step-invariant guard green. Changes to these files require the module's unit tests to pass before commit, and — because emulator IMEs only emit ASCII whitespace — parser/IME/keyboard changes additionally require a Nova real-device smoke test.
- **Per-File Ratchet Coverage (anti-hydra, 2026-12-12 retro)**: All ≥1500-line files plus SettingsSheet (frozen at 880) have per-file baselines in audit-guard gate 8; net growth inside a baseline file is a FAIL. Grow by extracting child component/sub-VM files; extraction refactors that lower a baseline are always allowed.
- **Commit Hygiene & Release Decoupling (2026-12-12 retro)**: One scope per commit (no five-in-one mega commits); release commits bump the version only.
- **Composition Semantics Precheck + Dirty-State Transitions (2026-12-14 retro)**: When combining a system component with scroll containers / keyboard / gestures / segment state, additionally search the FAQ for that *combination* (keywords: 嵌套滚动 / 多滚动容器 / 单例 / 键盘避让 / 滚动截图) — individual API prechecks are not enough (bindSheet's built-in SheetPage scroll vs an inner Scroll broke issue #6; HdsNavigation's single-instance blur state vs a 4-scroller binding pinned the blur on, surviving two releases). Any state bound to scroll/selection/segments must be verified along a **dirty-state transition path** (scroll midway → switch segment/page/close overlay); testing only clean states does not count.
- **Performance Baselines as Design Inputs (2026-12-14 retro)**: Consult measured baselines at design time, not after: parser 42ms/10KB → ~3035ms/600KB (linear ~5ms/KB, UI-thread sync parse of a large note can freeze ~3s); texture cap commonly 8192px (`hidumper -s 10 -a 'vktextureLimit'`, faqs-arkui-481). Any UI-thread sync parse/IO/snapshot path estimated >16ms needs progress feedback, a size guard, or async; chunked rendering must cap by **pixel height**, not fixed block count (a 6-block chunk containing one long code block can still exceed 8192px → snapshot 100001 fails silently).
- **Extreme-Condition Testing (Mandatory, 2026-12-26)**: After normal unit tests/smoke checks pass, run extreme-condition tests (both unit tests and live emulator verification) before merging or cutting a release: empty/null/zero/NaN/blank-line/long-unbroken-text/Unicode/special-char inputs, hidden-dir noise (`.history`/`.trash`), large-scale stress (thousands of notes, checking no `APP_FREEZE`/`14800024`), concurrent/cancel/dirty-state transitions, and platform/permission differences (phone vs foldable vs 2in1 vs tablet, `Documents/`/`userDir`, widgets, system dialogs). Never claim an unverified case passed.
