# EasyWindow Agent Guide

## Project

EasyWindow is a native macOS menu bar window manager written in Swift and SwiftUI. The product requirements and roadmap are in `Shoji自动平铺窗口软件产品需求文档.docx`; the README describes what the current code actually implements. When reporting status, treat the README and source as implementation evidence and the requirements document as the product target.

The current baseline is macOS 15 or later and Apple silicon (arm64), matching `Package.swift` and `scripts/build-app.sh`. Do not claim Intel support unless the build and release configuration have been changed and verified.

## Product goals and constraints

- Automatically arrange supported standard application windows with Grid, Columns, Rows, and Side layouts; support per-display profiles, a main-window ratio, window swapping, and sensible recovery when windows or displays change.
- Build toward the requirements in the product document: reliable tiling and exclusions, keyboard and pointer controls, stacks, focus and privacy modes, Tab View, multi-display and Spaces behavior, Setups, onboarding, settings, appearance, and release support.
- Treat Stage Manager, Spaces automation, protected/system windows, and other behavior limited by macOS public APIs as compatibility constraints. Do not promise behavior that has not been validated on supported macOS versions.
- Keep window management local. Do not capture window contents, record input, upload window activity, or persist window titles. Read titles only when a feature needs them at runtime, and do not put titles or document contents in settings, logs, or Setups.
- Keep the implementation layered around window discovery/macOS accessibility, deterministic layout logic, app state and settings, and UI. Prefer changes that preserve predictable window placement and do not let one unsupported window block the rest.

## Current implementation status

Implemented foundations include Accessibility authorization/onboarding, standard-window discovery and notifications, Grid/Columns/Rows/Side placement, main-window ratios, per-display profiles, current-Space filtering, display-change recovery, title-bar drag-to-swap, app tiling rules, pause/resume, launch-at-login preference, configurable global modifier shortcuts, and protocol boundaries for future license/updater integrations. The UI now follows the v2 design mockups for the status-bearing menu bar panel, a seven-section settings window, a five-step onboarding flow, a focused-window floating toolbar with drag, swap, make-main, session floating, and app exclusion actions, a deterministic dashed swap-target highlight with cancellation cleanup, deterministic window stacks with toolbar/menu/shortcut member cycling, reversible Focus/No peek/Clean Space modes with overlays and frame/order restoration, a Tab View overlay with in-memory titles and keyboard navigation, persistent Setups with `⌃⌥1…9` activation that launch missing apps and hide/restore non-scenario applications, persisted appearance preferences (mode, accent, highlight opacity, borders, reduced motion) applied to panels and the swap overlay, and an offline-safe local license state machine with an injected key-reference store; online license activation and signed updates remain visibly unavailable rather than faked. The XCTest suite has 91 cases covering layout, settings persistence and privacy, models, shortcut dispatch, toolbar geometry, window ordering, swap-target selection, stack assignment/cycling, reversible mode planning/restoration, Tab View navigation/selection, setup normalization/persistence, appearance planning, and license state transitions.

The README identifies online license activation and signed updates as not implemented. Production signing, hardened runtime, notarization, and validation of Stage Manager/Spaces behavior also remain outstanding. Update this section when implementation changes make it stale.

## Delivery roadmap

Use the product requirements document's staged roadmap to sequence work:

1. Behavior sampling: resolve items marked for real-device validation and record acceptance rules.
2. Core engine: authorization, window discovery, single-display layout, rearrangement, and exclusion behavior.
3. Interaction: menu bar and settings, shortcuts, swapping, stacks, and focus feedback.
4. Multi-display and advanced modes: display profiles, Spaces, Focus, No peek, Clean Space, and Tab View.
5. Polish and release: onboarding, Setups, appearance, licensing/updating, performance and privacy review, and release packaging.

Prioritize the document's P0 requirements before P1, then P2, while respecting dependencies and the current implementation. Keep acceptance criteria tied to observable behavior in the requirements document.

## Development and verification

- Use the existing Swift Package structure and macOS frameworks. Keep layout behavior deterministic and cover layout changes with focused tests.
- After a code change, run the narrowest relevant check. Available project checks include `./scripts/check-layout-smoke.sh` and, when a full Xcode test SDK is installed, `swift test`. Use `./scripts/build-app.sh` to verify the arm64 app build when the change affects packaging or integration.
- Report checks that could not run and why. Never claim a check passed unless it was run successfully.
- Do not commit generated build output, credentials, signing material, or unrelated user changes.

## GitHub commit and push workflow

Every completed logical task must produce one reviewable Git commit and be pushed to the existing GitHub repository.

1. Before editing, inspect the checkout, current branch, remote, and worktree status. Preserve unrelated changes and stage only files belonging to this task.
2. Finish the task and run relevant checks before committing. Use a concise commit message that states the change.
3. Commit the task's changes, then push that commit to the configured GitHub remote and intended branch. Do not rewrite or force-push shared history.
4. Confirm the push succeeded before saying the change is on GitHub. If there is no Git checkout/remote, the push is rejected, or credentials/network access are unavailable, keep the local work intact and report the exact blocker; do not initialize a new repository or claim the commit was pushed.
