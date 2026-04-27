# OpenWhispr

Fork of [MrPrinceRawat/OpenWhispr](https://github.com/MrPrinceRawat/OpenWhispr) — a voice-to-text dictation app for macOS that runs fully on-device using WhisperKit and Qwen3 0.6B.

## How It Works

1. Hold **Fn** to record, release to transcribe
2. WhisperKit transcribes audio on the Neural Engine
3. Qwen3 0.6B polishes grammar/tone (skipped if tone is "raw" or polishing is off)
4. Custom dictionary corrections applied as a final pass
5. Text pasted via Accessibility API

## Pill HUD Colors

- **Orange** — recording
- **Blue** — Qwen3 polishing
- **Purple** — summarize mode (Ctrl+Fn) or question mode (Option+Fn)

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

- `OpenWhispr/AppDelegate.swift` — main pipeline: recording, transcription, paste, edit monitoring, dictionary learning
- `OpenWhispr/DictionaryStore.swift` — custom dictionary storage and application
- `OpenWhispr/SettingsView.swift` — settings UI including dictionary management
- `OpenWhispr/Transcriber.swift` — WhisperKit transcription wrapper
- `OpenWhispr/TextProcessor.swift` — Qwen3 LLM polishing, summarizing, Q&A
- `OpenWhispr/PillWindow.swift` — floating HUD states and colors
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

## Features Added in This Fork

### Dictionary on/off toggle (SettingsView.swift, AppDelegate.swift)
- Added an "Enable dictionary corrections" toggle at the top of the Dictionary section in Settings (`@AppStorage("dictionaryEnabled")`, defaults to `true`).
- `AppDelegate` checks this setting before applying dictionary corrections AND before starting edit monitoring, so disabling it fully stops both applying and learning corrections immediately.

### 6. Dictionary learning not gated by toggle (AppDelegate.swift)
- **Problem:** `startEditMonitoring()` was called unconditionally after every paste, regardless of whether `dictionaryEnabled` was on or off. The toggle only stopped corrections from being applied — the app still watched edits and saved new entries.
- **Fix:** Added `dictionaryEnabled` check before calling `startEditMonitoring()`, matching the existing check before `apply()`.

### Debug log privacy cleanup (Transcriber.swift, TextProcessor.swift)
- Removed print statements that logged transcribed text and Q&A content to the macOS Console in plaintext.
- Operational logs (model loading, errors) are retained; only user speech content was removed.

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

## Known Behaviors (Not Bugs)

- LLM still runs even when polishing is off — it just uses a lighter prompt (formatting only, no rephrasing). Only "raw" tone skips it entirely.
- Per-app tone list only shows apps running at the moment Settings is opened — it's a snapshot, not live.

## Under Investigation

### Auto-paste sometimes falls back to "Copied — press Cmd+V" (`AppDelegate.swift`)
- **Symptom:** Consistently fails to auto-paste in any app not set to "raw" tone — shows "Copied — press Cmd+V" every time. Works fine for "raw" tone apps.
- **Root cause:** Timing. For non-raw apps, the LLM polishing step (`textProcessor.process()`) runs before paste, adding several seconds of delay. By the time `pasteText()` calls `frontmostAppHasTextFocus()`, the focused element has drifted (app lost focus momentarily, UI updated, etc.) and the check returns false. Raw tone skips the LLM step, so paste fires immediately while focus is still on the text field.
- **Proposed fix:** Remove the `frontmostAppHasTextFocus()` guard entirely and always attempt auto-paste when Accessibility is trusted. The text is already on the clipboard as a fallback either way.
- **Status:** Root cause confirmed. Fix identified but not yet implemented.
