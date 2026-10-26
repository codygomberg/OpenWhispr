# OpenWhispr

Fork of [MrPrinceRawat/OpenWhispr](https://github.com/MrPrinceRawat/OpenWhispr) — a voice-to-text dictation app for macOS that runs fully on-device using WhisperKit (or Parakeet v3 via FluidAudio) and Qwen3 0.6B.

## How It Works

1. Hold **Fn** to record, release to transcribe
2. WhisperKit transcribes audio on the Neural Engine
3. Qwen3 0.6B polishes grammar/tone (skipped if tone is "raw" or polishing is off)
4. Custom dictionary corrections applied as a final pass
5. Text pasted via Accessibility API

## Notch Island Colors

The HUD is a Dynamic Island-style indicator that expands from the MacBook Pro notch. On non-notch Macs it falls back to the original floating pill at the bottom of the screen.

- **Red dot + waveform** — recording
- **Spinner** — transcribing
- **Sparkles** — Qwen3 polishing
- **Purple waveform** — summarize mode (Ctrl+Fn)
- **Blue waveform** — question mode (Option+Fn)
- **Orange lock** — locked recording (double-tap Fn); hover shows ■ stop and ✕ cancel buttons

## Hotkeys

| Shortcut | Action |
|----------|--------|
| Hold **Fn** | Dictate |
| Double-tap **Fn** | Lock recording |
| **Ctrl+Fn** | Summarize mode |
| **Option+Fn** | Ask a question (answer shown in pill, not pasted) |
| **Escape** | Cancel |
| **Ctrl+Cmd+V** | Re-paste last transcription |

## Key Files

- `OpenWhispr/AppDelegate.swift` — main pipeline: recording, transcription, paste, edit monitoring, dictionary learning, menu bar menu
- `OpenWhispr/DictionaryStore.swift` — custom dictionary storage and application
- `OpenWhispr/Theme.swift` — light/dark color tokens, spacing/radius scale, `KeyCap` view
- `OpenWhispr/UnifiedWindowController.swift` — main window (standard NSWindow; Dock icon while open; remembers frame)
- `OpenWhispr/MainAppView.swift` / `SidebarView.swift` — NavigationSplitView shell, sidebar + model status chip
- `OpenWhispr/HistoryStore.swift` — history.json (last 500 entries, now with `appBundleID`) + stats.json (lifetime daily totals)
- `OpenWhispr/HomeView.swift` — Home page: words dictated, time saved, speed, streaks, activity heatmap, top apps, recent
- `OpenWhispr/HistoryView.swift` — History page (day groups, search, copy/delete, confirm-before-clear)
- `OpenWhispr/StyleView.swift` — Style page: tone cards, style description, per-app tones; also shared `PageHeader`/`PageSection`
- `OpenWhispr/DictionaryView.swift` — Dictionary page + Add Word sheet; shared `SearchField`
- `OpenWhispr/SettingsView.swift` — grouped Settings form (General, Polishing, Models, Shortcuts, Permissions)
- `OpenWhispr/OnboardingView.swift` — 5-step onboarding (welcome, mic, accessibility, try it, style)
- `OpenWhispr/Transcriber.swift` — speech-to-text: `SpeechEngine` (Whisper Small / Parakeet v3), loading, switching, shared cleanup filters, timing
- `OpenWhispr/TextProcessor.swift` — Qwen3 LLM polishing, summarizing, Q&A
- `OpenWhispr/PillWindow.swift` — notch island HUD: window positioning, `NotchShape`, state transitions, fallback pill for non-notch Macs
- `OpenWhispr/ToneManager.swift` — per-app tone overrides

## Bugs Fixed in This Fork

### 1. Dictionary corrections not applying (DictionaryStore.swift, AppDelegate.swift, SettingsView.swift)
- **Problem:** `AppDelegate` and `SettingsView` each created their own `DictionaryStore()` instance. Entries added in Settings were saved to disk but the `AppDelegate` instance never reloaded — so corrections never applied during transcription.
- **Fix:** Made `DictionaryStore` a singleton (`static let shared = DictionaryStore()`). Both files now use `DictionaryStore.shared`.

### 2. Auto-learning from edits never triggered (AppDelegate.swift)
- **Problem:** `startEditMonitoring()` was fully implemented but never called after a paste, so the app never watched for user corrections.
- **Fix:** Added `self.startEditMonitoring(pastedText: finalText)` after a successful paste in `AppDelegate`.

### 3. Dictionary learning too aggressive — mass false entries (AppDelegate.swift)
- **Problem:** When pasting into a field with existing text, `findBestMatch` only needed 50% word overlap to consider an alignment valid. Bad alignments caused every differing word to be saved as a correction.
- **Fix 1:** Raised match threshold from 50% to 80% in `findBestMatch`.
- **Fix 2:** If more than 3 words changed in a single paste, skip learning entirely — that many differences almost certainly means a bad alignment, not real corrections.

### 4. "Downloading model" message shown on every launch (Transcriber.swift)
- **Problem:** `checkAndDownload()` unconditionally set `modelState = .downloading(progress: 0)` before calling `WhisperKit.download()`. Since WhisperKit caches the model locally, no real download happens after the first run — but the UI always showed the downloading message.
- **Fix:** Removed the upfront state assignment. The state now only transitions to `.downloading` inside the progress callback, which only fires during a real network download.

### 5. Pill HUD visible when idle (PillWindow.swift)
- **Problem:** The pill always showed as a thin line at the bottom of the screen even when the app was idle, which was distracting. The menu bar icon is sufficient to indicate the app is running.
- **Fix:** `setState(.idle)` now calls `orderOut(nil)` to hide the window. Any non-idle state calls `orderFrontRegardless()` to show it. The pill only appears when something is actually happening (recording, transcribing, polishing).

### 6. Dictionary learning not gated by toggle (AppDelegate.swift)
- **Problem:** `startEditMonitoring()` was called unconditionally after every paste, regardless of whether `dictionaryEnabled` was on or off. The toggle only stopped corrections from being applied — the app still watched edits and saved new entries.
- **Fix:** Added `dictionaryEnabled` check before calling `startEditMonitoring()`, matching the existing check before `apply()`.

### Dynamic Island-style notch HUD (PillWindow.swift)
- **Problem:** The floating pill HUD appeared at the bottom of the screen, disconnected from any natural screen anchor.
- **Change:** Replaced with a Dynamic Island-style indicator that expands downward from the MacBook Pro notch. Uses a custom `NotchShape` (flat top, rounded bottom) with a black background that visually merges with the physical notch. Window level raised above the menu bar (`mainMenu + 3`) so it can overlay the notch area. Animation updated to a spring curve (0.16, 1, 0.3, 1) for a characteristic snap feel. On non-notch Macs, falls back to the original floating capsule pill at `y = 12`.
- **Key details:** `notchHeight` is read from `NSScreen.safeAreaInsets.top`. Each state view uses an `islandContent` helper that adds a top spacer equal to the notch height so content sits visually below the physical notch.

### HUD expands horizontally instead of dropping down (PillWindow.swift)
- **Problem:** State transitions (recording → transcribing → polishing) animated by changing window height, causing the island to visually drop down and snap back up.
- **Change:** All single-line states now share a fixed `contentH = 40`. Only the `answer` state (multi-line text) keeps `contentH = 84`. With height constant, the animation only changes width — the island spreads left/right instead of growing vertically.

### P1. Settings loaded a second copy of the speech model (SettingsView.swift, AppDelegate.swift, UnifiedWindowController.swift, OpenWhisprApp.swift)
- **Problem:** `SettingsContentView` created its own `Transcriber()` and called `checkAndDownload()` on appear — a second ~464 MB Whisper instance every time Settings opened.
- **Fix:** `AppDelegate.transcriber` is the only instance (no longer `private`). It's injected as an `@EnvironmentObject` into the main window and the ⌘, Settings scene. **Never create a second `Transcriber()`.**

### P2. Auto-paste fell back to "Copied — press Cmd+V" in every non-raw app (AppDelegate.swift)
- **Problem:** `pasteText()` required `frontmostAppHasTextFocus()`. After polishing (several seconds), focus often read as lost even though the cursor was still in the field.
- **Fix:** Paste is attempted whenever Accessibility is trusted; the "Copied" message only shows when it isn't. `frontmostAppHasTextFocus()` is now unused (kept, not deleted).

## Features Added in This Fork

### FP1 — Polish pass (tag `FP1`)
- **Light/dark mode:** follows the system. All colors are adaptive tokens in `Theme.swift` (warm paper / warm graphite). No `preferredColorScheme(.light)` anywhere.
- **Main window:** standard `NSWindow` instead of a floating panel. App shows in the Dock/⌘Tab while it's open, back to menu-bar-only when closed. Remembers size/position (re-applies the frame after swapping the hosting controller, which otherwise shrinks the window).
- **Navigation:** native sidebar — History, Style, Dictionary, Settings — with a black "island" model-status chip and a "Hold fn to dictate" hint.
- **Style page:** tone cards with examples, style description, per-app tones with app icons, inline tone pickers, and "Choose App…" to add apps that aren't running.
- **Dictionary page:** searchable list, Add Word sheet (blocks identical pairs, which the store silently ignores).
- **Settings:** grouped form — General, Polishing, Models, Shortcuts (key-caps), Permissions (live mic/Accessibility status).
- **History:** day groups, word count + duration, copy feedback, click to expand, **Clear All asks first**.
- **Onboarding:** 5 steps — welcome, microphone, Accessibility, try it, style.
- **Notch HUD:** one shared recording view (same colors/icons per mode), 11pt icons, smooth waveform, cross-fades, polishing shimmer, ■/✕ hover buttons on locked recordings (call the same paths as fn / Escape). Geometry untouched.
- **Menu bar menu:** status line, Open, Paste Last Transcription (⌃⌘V), Settings…, Grant Accessibility (when needed), Quit.

### FP2 — Home page with stats (tag `FP2`)
- New first sidebar item; the window opens on Home.
- **Hero:** total words dictated + time saved vs typing at 45 wpm (typing time minus speaking time).
- **Tiles:** speaking speed (words ÷ recording minutes — includes pauses; "—" until 10s recorded), current/longest streak (current counts from yesterday if nothing yet today), words this week.
- **Activity heatmap:** last 20 weeks, Sun–Sat columns, five bands (0 / 1–249 / 250–499 / 500–749 / 750+) in the app's ink color; hover shows date + words above the grid.
- **Where you dictate:** top 5 apps by words (only dictations made after FP2 record their app).
- **Data:** `stats.json` holds per-day words, seconds, dictations and words per app.

### FP3 — Parakeet v3 speech model option (tag `FP3`)
- **Library:** [FluidAudio](https://github.com/FluidInference/FluidAudio) 0.17.x (Apache 2.0, no sub-dependencies), pinned to `upToNextMinorVersion` from 0.17.7 — pre-1.0, so a minor bump may break the API.
- **Settings → Models:** picker between Whisper Small (code default) and Parakeet v3, live status, "Last transcription took X.XXs". Choice stored in `UserDefaults` key `speechEngine` (`whisper-small` / `parakeet-v3`).
- **Switching** frees the old model (`whisperKit = nil` / `AsrManager.cleanup()`) before loading the new one; fn is ignored until `.ready`. Measured: ~628 MB after switching vs ~602 MB fresh — no double-loading.
- **Parakeet download:** once, ~500 MB, to `~/Library/Application Support/FluidAudio/Models/`; progress shows in the notch only when not already cached. Whisper stays in `~/Documents/huggingface/`.
- **Parakeet covers 25 European languages** (Whisper: 99). "Always English" translation still works — Qwen3 does it.
- Both engines go through the same noise-tag / repetition filters (`Transcriber.clean`).
- codygomberg tested 2026-10-26: Parakeet "very fast and good". Backfilled from history on first run. **Stats survive deleting/clearing history** (counts only, no text). `DictationEntry.appBundleID` is optional, so older history.json files still load.

### Dictionary on/off toggle (SettingsView.swift, AppDelegate.swift)
- Added an "Enable dictionary corrections" toggle at the top of the Dictionary section in Settings (`@AppStorage("dictionaryEnabled")`, defaults to `true`).
- `AppDelegate` checks this setting before applying dictionary corrections AND before starting edit monitoring, so disabling it fully stops both applying and learning corrections immediately.

### Debug log privacy cleanup (Transcriber.swift, TextProcessor.swift)
- Removed print statements that logged transcribed text and Q&A content to the macOS Console in plaintext.
- Operational logs (model loading, errors) are retained; only user speech content was removed.

## Code Improvements

- **DictionaryStore regex caching** (`DictionaryStore.swift`) — `apply()` previously compiled a new `NSRegularExpression` on every call for every dictionary entry. Patterns are now compiled once on load/add and cached, so transcription is faster with larger dictionaries.
- **DictionaryStore singleton enforced** (`DictionaryStore.swift`) — `init()` is now `private`, so the compiler prevents accidental second instances (the root cause of bug #1).
- **HistoryStore fileURL** (`HistoryStore.swift`) — converted from a computed var (which called `createDirectory` on every save/load) to a stored `let` set once in `init()`.
- **Edit monitor simplified** (`AppDelegate.swift`) — replaced a 10-tick repeating timer with a single `asyncAfter(10s)`. The old timer fired 10 times but only did meaningful work on the last tick.
- **Redundant accessibility check removed** (`AppDelegate.swift`) — `guard trusted && hasFocus` simplified to `guard hasFocus` since `hasFocus` already short-circuits on `trusted`. (Superseded by P2.)
- **Model name in one place** (`Transcriber.swift`) — `Transcriber.modelVariant` / `modelDisplayName` instead of hard-coded strings.

## Building

```bash
bash build-dmg.sh
```

Produces `OpenWhispr.dmg` in the project root. The Qwen3 model file (`qwen3-0.6b-q4_k_m.gguf`) is not in the repo — copy it from the installed app if needed:

```bash
cp /Applications/OpenWhispr.app/Contents/Resources/qwen3-0.6b-q4_k_m.gguf OpenWhispr/
```

## GitHub

- Fork: `github.com/codygomberg/OpenWhispr`
- PR open at: `github.com/MrPrinceRawat/OpenWhispr/pull/1`
- **Do not delete the fork until the PR is merged or closed** — deleting it breaks the PR branch.
- Git identity set to `developer <dev@localhost>` — no personal data in commit history.

### Creating Releases

`gh release create` fails with a spurious "workflow scope required" error even when that scope is granted. Use the API directly instead:

```bash
# 1. Create the release
gh api repos/codygomberg/OpenWhispr/releases \
  --method POST \
  --field tag_name=v1.x \
  --field name="OpenWhispr v1.x" \
  --field body="release notes here"

# 2. Upload the DMG (use the release ID returned above)
curl -X POST \
  -H "Authorization: token $(gh auth token)" \
  -H "Content-Type: application/octet-stream" \
  "https://uploads.github.com/repos/codygomberg/OpenWhispr/releases/RELEASE_ID/assets?name=OpenWhispr.dmg" \
  --data-binary @OpenWhispr.dmg
```

## Known Behaviors (Not Bugs)

- LLM still runs even when polishing is off — it just uses a lighter prompt (formatting only, no rephrasing). Only "raw" tone skips it entirely.
- The "Open apps" list in Style → Add App is a snapshot of running apps; use "Choose App…" for anything else.
- `HistoryPopupView` (HistoryView.swift) is not opened anywhere — ⌃⌘V pastes the latest entry directly. Kept for a possible future shortcut.
- Test (Debug) builds are a different code signature from the installed app, so macOS asks for Accessibility again — and may forget it after each rebuild. Toggle it off/on in System Settings → Privacy & Security → Accessibility.

## Current State & Active Work (updated 2026-10-26)

Plan: polish first (FP1), then Home + stats (FP2), then Parakeet v3 as an optional speech model (FP3). Full plan: `~/.claude/plans/take-a-look-at-valiant-wave.md`.

- **FP1** — done and confirmed by codygomberg; tagged `FP1`. Not yet built into a DMG/installed.
- **FP2** — done and confirmed by codygomberg; tagged `FP2`.
- **FP3** — done and confirmed by codygomberg; tagged `FP3`. Parakeet v3 is now the default for new installs (commit after the FP3 tag).
- **Installed 2026-10-26:** FP1–FP3 built with `build-dmg.sh` and copied to /Applications. Previous version kept as `backup/OpenWhispr-v1.0.dmg` (gitignored); the backed-up .app was deleted at codygomberg's request. Not pushed or released to GitHub.
- **Whisper model files deleted** from codygomberg's Mac (`~/Documents/huggingface`, 2026-10-26) — codygomberg uses Parakeet. Picking Whisper in Settings re-downloads it (~464 MB).
- **Possible later FPs:** Command Mode, Snippets, Backtrack, Apple Foundation Models for polishing.
- **Locked files:** none.
- **Test builds:** compile into the session scratchpad with `xcodebuild … -derivedDataPath <scratchpad>/DerivedData`, not `build-dmg.sh` (it deletes `build/` and the existing DMG).
