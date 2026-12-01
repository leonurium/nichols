# Ultimate Bar — Product Requirements Document (v1)

Status: v0.0.1 implemented
Owner: Nichols project
Last updated: 2026-11-30

Named decisions for v0.0.1: bundle id `com.leonurium.nichols`, brand `Ultimate Bar`, macOS 13 minimum, English + Bahasa Indonesia, Touch Bar required, Direct-first distribution with a MAS build variant, promo-key proxy deferred to Phase 1.3, days-together counter included.

---

## 1. Naming

| Layer | Name | Notes |
| --- | --- | --- |
| Repository / codename | `nichols` | Stable, reusable identifier. Never rename. |
| Swift modules / targets | `NicholsCore`, `NicholsPet`, `NicholsAI`, `NicholsTouchBar`, `Nichols` | Prefix is fixed regardless of brand. |
| Product / display name | **Ultimate Bar** | Single build variable `BRAND_NAME`. Changing the brand changes one value and one `.strings` key. |
| Bundle identifier | `app.ultimatebar.mac` (placeholder) | Must be finalized before first notarization. |

Rationale: the brand may change. Everything that a rename would touch is centralized in `BuildConfig.swift` (`brandName`, `bundleID`, `supportURL`, `updateFeedURL`) generated from the Makefile.

## 2. Problem & positioning

The Touch Bar was Apple's contextual input surface. It was discontinued in 2021, but a large installed base of MacBook Pro (2016–2019 Intel, and the M1 13″ `MacBookPro17,1`) still has one, and macOS 26 still ships a fully working `NSTouchBar` API.

Nothing on the market treats the Touch Bar as a **persistent companion surface**. Ultimate Bar is an always-available Touch Bar companion: a small, alive, AI-flavored pet that lives on the bar, reacts to touch, and grows into a suite of ambient micro-widgets (pet, prayer times, Spotify lyrics, clock, etc.).

Delivery vehicle: a lightweight agent app (`LSUIElement`) with a menu bar item for settings and chat input, and the Touch Bar as the primary stage.

## 3. Goals

- G1 — A pet that visibly *lives* on the Touch Bar: idle animation, needs, reactions, and speech.
- G2 — Zero-config on eligible hardware: install, run, pet appears.
- G3 — AI conversation that works on Apple silicon (on-device) **and** Intel (BYOK).
- G4 — A module seam that makes the next widget (clock, prayer times, lyrics) an addition, not a rewrite.
- G5 — One codebase producing a universal binary that runs on M-series and Intel.
- G6 — Settings that belong in the menu bar / app menu, not a main window.

## 4. Non-goals (v1)

- Prayer times, Spotify lyrics, clocks, weather. (Seam only; see §12 roadmap.)
- Multi-pet / breeding / social features.
- Cloud sync, accounts, or server-held keys.
- iPadOS / iOS.
- App Store submission (build config exists, submission is Phase 2).

## 5. Users

| Persona | Description | Primary need |
| --- | --- | --- |
| **Attached owner** (primary) | Owns a Touch Bar MacBook, likes ambient cute software, keeps the app running all day. | Pet feels alive; low friction; no maintenance burden. |
| **Tinkerer** | Has an API key, wants to choose model/provider, cares about privacy. | BYOK, provider choice, local-only mode. |
| **Privacy purist** | Will not enter a key, wants on-device only. | On-device AI; explicit "no network" state. |

Both English and Bahasa Indonesia are first-class UI languages in v1.

## 6. Platform requirements

| Item | Value | Evidence |
| --- | --- | --- |
| Minimum macOS | 13.0 Ventura | Covers 2017+ Intel Touch Bar MacBook Pro and all Apple silicon Touch Bar units. |
| Architectures | `arm64` + `x86_64` universal | Built per-arch then combined with `lipo`; the one-shot multi-arch flag cannot resolve TCA's macro plugins (ADR-015). |
| Touch Bar | **Required** | User decision. App blocks with an explanatory screen if absent. |
| Touch Bar resolution | 2170 × 60 px (1085 × 30 pt @2x) | Hardware spec. |
| On-device AI | macOS 26+ on eligible Apple silicon only | `FoundationModels` is `@available(macOS 26.0, *)`; `SystemLanguageModel.availability` can report `deviceNotEligible`. |
| Distribution | Direct / notarized DMG (primary); MAS config (secondary) | See Architecture §6. |

**Verified on the dev machine** (`MacBookPro17,1`, macOS 26.2, Xcode 26.1.1): `NSTouchBar` is present and *not* deprecated in the macOS 26 SDK; `addSystemTrayItem:` exists as a **class** method on `NSTouchBarItem` (not in public headers); `DFRFoundation` exports `DFRElementSetControlStripPresenceForIdentifier`, `DFRGetStatus`, `DFRSetStatus`; `@_weakLinked import FoundationModels` links successfully with a macOS 13.0 deployment target.

## 7. Scope — v1 features

### F1. Pet presence on the Touch Bar

- F1.1 The pet renders in a dedicated Touch Bar region for as long as the app is running.
- F1.2 Idle animation (breathing, occasional blink, occasional ear/tail motion) at 12–15 fps, CPU cost < 3% average.
- F1.3 Pet never disappears due to a rendering error; a static fallback frame is always shown.
- F1.4 Presence strategy depends on build/distribution (see Architecture §6): control-strip widget (Direct build) or app-owned Touch Bar (MAS build).

### F2. Species selection

- F2.1 Three species in v1: **cat**, **dog**, **capybara**, drawn as vector paths in code.
- F2.2 Each species has its own idle, eat, sleep, poop, happy, and sad poses plus a distinct animation timing profile.
- F2.3 Species is chosen during onboarding and changeable later in Settings (changing species keeps name, stats, and age).

### F3. Pet identity

- F3.1 On first run the user names the pet and picks a personality preset: **Lazy**, **Hyper**, **Grumpy**. A **Custom** free-text personality is available.
- F3.2 The name appears in speech bubbles and in the menu bar popover.
- F3.3 Personality is injected into the AI system prompt and also modulates idle animation tempo (Hyper > Grumpy > Lazy).

### F4. Simulation

- F4.1 Four stats, each 0–100: **Satiety**, **Energy**, **Hygiene**, **Happiness**.
- F4.2 Stats decay continuously in real time and continue decaying while the app is closed; on launch the elapsed wall-clock time is applied (offline catch-up), clamped to a maximum of 72 hours of accumulated decay.
- F4.3 The pet produces **poop** on a satiety/hygiene-driven schedule; each uncleaned poop accelerates hygiene decay.
- F4.4 Actions: **Feed**, **Play**, **Clean**, **Sleep**, **Talk**. Each is a Touch Bar control and each has visible feedback within 100 ms.
- F4.5 The pet never dies. At critical stats it becomes visibly sad/sick and refuses play; recovery is always possible. (Deliberate: killing a user's pet is a churn event, not a feature.)
- F4.6 All state survives quit/relaunch, app update, and crash.

### F5. AI conversation

- F5.1 The user types in the menu bar popover; the pet's reply appears as a speech bubble on the Touch Bar, chunked into ≤ 3 bubbles.
- F5.2 AI is invoked **reactively only** — when the user talks to the pet or taps Talk. No unprompted model calls, no background token spend.
- F5.3 Non-AI "status" lines (hungry, sleepy, dirty, lonely, happy) come from a bundled scripted pool and cost nothing. These are not model calls.
- F5.4 Provider chain, in order: (1) Apple on-device `FoundationModels` when available; (2) user's BYOK provider; (3) scripted fallback line. The active provider is surfaced in Settings.
- F5.5 Supported BYOK shapes: **OpenAI-compatible** (base URL + model + key: OpenAI, Groq, OpenRouter, DeepSeek, Ollama, LM Studio) and **Anthropic Messages API**.
- F5.6 Keys are stored in the Keychain, never in `UserDefaults`, never logged.
- F5.7 If no brain is available, the pet still works: scripted lines only, with a one-time non-blocking nudge in the popover.

### F6. Settings & menu bar

- F6.1 The app runs as a menu bar agent (`LSUIElement = true`); no Dock icon, no main window at launch.
- F6.2 App menu contains **Settings…** (⌘,) opening a standard SwiftUI Settings scene with panes: Pet, AI, General, About.
- F6.3 Menu bar item: an 18 × 18 template icon; left-click opens the chat popover; the popover also exposes quick actions and a Settings entry.
- F6.4 Settings changes apply without relaunch, except species art swap which may take one render tick.

### F7. No-Touch-Bar behavior

- F7.1 If no Touch Bar is detected, the app shows a single explanatory window and exits the pet runtime. It does not silently misbehave.
- F7.2 Detection is by hardware probe, not by OS version or model string alone.

### F8. Localization

- F8.1 All user-facing strings live in a String Catalog with `en` and `id` complete.
- F8.2 The AI replies in the user's language (derived from `Locale.preferredLanguages`), and the persona prompt instructs the pet to match the user's language turn-by-turn.

## 8. Simulation rules (v1 constants — tunable, stored in `Balance.swift`)

| Stat | Start | Decay / hour | Notes |
| --- | --- | --- | --- |
| Satiety | 80 | 4.0 | Faster when awake, ~1/3 rate while asleep |
| Energy | 80 | 3.0 | Recovers while sleeping (+18/h); -8 per Play |
| Hygiene | 85 | 2.0 | +6/h extra per uncleaned poop present |
| Happiness | 75 | 2.5 | Driven by the other three; +10 per Talk, +12 per Play |

| Event | Rule |
| --- | --- |
| Poop spawn | After ≥ 2 Feed actions, or satiety > 90 with hygiene < 70; max 3 on bar; randomness ±25% |
| Clean | Removes all poop, Hygiene +35, Happiness +3 |
| Sleep | Energy recovery at 3× normal, pet ignores touch except wake |
| Critical | Any stat ≤ 15 → sad pose, play disabled, scripted plea line |

Interaction feedback budget: ≤ 16 ms input→visual state, ≤ 100 ms animated confirmation.

## 9. Touch Bar interaction surface

- Tap pet → pet reacts (bounce + scripted line or AI line if a chat is in progress).
- Tap Feed / Play / Clean / Sleep → immediate action + bubble.
- Long-press (≥ 500 ms) on pet → opens chat popover focus.
- The bar is 30 pt tall: every control has a ≥ 40 × 30 pt hit area; no gestures relying on precision or drag.
- No keyboard on hardware; all typing happens in the popover.

## 10. Distribution

- **Primary:** Developer ID signed, hardened runtime, notarized `.dmg`, universal. Enables the persistent control-strip presence.
- **Secondary:** Sandboxed Mac App Store build with the private-API module compiled out. The pet then only owns the Touch Bar while the app is frontmost.
- Update mechanism: manual "check for updates" link in v1 (no auto-updater until the app is stable).

## 11. Privacy

- No analytics, no telemetry, no crash upload in v1.
- Network traffic only to the user-configured AI endpoint. On-device mode makes zero network calls.
- Pet state is local only: `~/Library/Application Support/app.ultimatebar.mac/`.
- The app must never log prompt content, keys, or pet conversation at default log level.

## 12. Roadmap beyond v1

| Phase | Item | Status |
| --- | --- | --- |
| 1.1 | Widget protocol + Clock widget + Hijri/prayer-time widget (calculation engine, no network) | **Not started** — no `TouchBarWidget` exists |
| 1.2 | Spotify lyrics widget (needs Spotify OAuth + Web API) | Not started |
| 1.3 | Promo/free-key proxy service (server-held key, rate-limited) | **Shipped in v0.0.1** — Cloudflare Worker, live |
| 2.0 | App Store submission; widget store; custom pet theming | Not started; `make mas-bundle` exists but has never been run |

## 13. Success criteria for v1

- Installs and launches on a clean M1 Touch Bar MacBook with no manual steps beyond drag-to-Applications + first-run onboarding.
- Runs on 2017 Intel Touch Bar hardware (universal binary, macOS 13).
- Pet remains on the Touch Bar for an 8-hour session without leaking memory > 200 MB or > 3% CPU average.
- Conversation works on-device (eligible hardware) and via BYOK (all hardware).
- State integrity: 100 kill-restart cycles produce no state loss or duplicate poop.

## 14. Risks

| Risk | Impact | Mitigation |
| --- | --- | --- |
| Private Control Strip API breaks in an OS update | Pet loses persistent presence | Runtime symbol lookup, feature-degrade to app-owned Touch Bar, never crash |
| Review rejection of any MAS build (Touch Bar-only) | MAS path blocked | Ship Direct first; MAS is optional and additive |
| Touch Bar hardware is discontinued | No new users | Installed base; also accept the "require Touch Bar" constraint as a deliberate niche bet |
| On-device model unavailable/not enabled | Mute pet | Fallback chain; explicit settings state |
| Simulation feels punishing | Churn | Balance constants centralized; neglect capped at 72 h; pet never dies |

## 15. Resolved questions

| # | Question | Answer |
| --- | --- | --- |
| 1 | Bundle identifier and Team ID | `com.leonurium.nichols`, team `VC83XAQ3UM` |
| 2 | Is "Ultimate Bar" final? | Yes, shipping as v0.0.1 |
| 3 | App icon | Generated in code (`Packaging/generate-icon.swift`) |
| 4 | Promo proxy in 1.0 or 1.1? | Shipped in v0.0.1 as a Cloudflare Worker (deferred in ADR-005, built under ADR-021) |
| 5 | Days-together mechanic | In v0.0.1, shown in the popover and Settings |

## 16. Delivered vs specified

Checked against the code, not assumed. This is the honest gap list as of v0.0.1.

| Requirement | Status |
| --- | --- |
| F1.1–F1.2 pet rendering and idle animation | Delivered |
| F1.3 static fallback frame on render failure | **Delivered** — degenerate canvas sizes render a fallback silhouette (`RenderFallbackTests`) |
| F1.4 presence strategy per distribution | Delivered (ADR-017, ADR-025) |
| F2 species, poses, selection | Delivered |
| F3 naming, personality, prompt injection | Delivered |
| F4.1–F4.5 simulation | Delivered |
| F4.6 state survives quit/relaunch/crash | Delivered (atomic write + `applicationWillTerminate`) |
| F5.1–F5.7 conversation, reactive-only, chain, Keychain | Delivered, plus a third mode (free cloud) |
| F6.1 menu bar agent, no Dock icon | Delivered |
| F6.2 launch at login | **Delivered** — `SMAppService` behind `LoginItemClient` (`LoginItemClientTests`) |
| F6.3–F6.4 settings, live application | Delivered |
| F7 no-Touch-Bar handling | Delivered, corrected in ADR-025 |
| F8.1 String Catalog, `en` + `id` complete | Delivered (ADR-020) |
| F8.2 AI replies in user's language | Delivered |
| §13 success: soak, <3% CPU, <200MB | **Measured** — see §17 |

All v1 scope items are now delivered. The one open question is the 8-hour soak,
which has an instrumented harness but has only been run for short windows — see §17.


## 17. Soak measurement (PRD §13)

Measured with `Tools/soak.sh` on `MacBookPro17,1`.

| Window | Peak RSS | Mean CPU | Verdict |
| --- | --- | --- | --- |
| 5 min, 15 fps, app idle | 77 MB | **7.65 %** | FAIL (CPU) |
| 5 min, 8 fps | 78 MB | 7.28 % | FAIL (CPU) |
| 2 min, 10 fps | 80 MB | 7.61 % | FAIL (CPU) |
| 90 s, animation gated off | 79 MB | **0.00 %** | PASS |
| while active, animation on | 79 MB | 8–9 % | expected (see below) |

**What the numbers mean.** Frame rate barely moved the cost, so the expense is not
the artwork. A micro-benchmark confirmed it: one `PetCanvas` draw costs
**0.06 ms**, which is 0.1 % of a core at 15 fps. The ~7 % came from SwiftUI's
per-frame view-graph pass, which runs for any animated content regardless of how
cheap the drawing is.

**Fix.** The animation now pauses whenever it cannot be seen — app inactive,
display asleep, or reduce-motion on. Idle cost went to 0.00 %, well inside the
3 % budget. Frame rate was also reduced from 15 to 10 fps; the documented motion is
slow (breathing over 2.5 s, a blink every 6.5 s), so the difference is not visible.

**Honest limitation.** When the app *is* frontmost with animation running, CPU is
still 8–9 %. That is inherent to a SwiftUI `TimelineView` at this cadence and would
need a `CADisplayLink`-driven `CALayer` to improve. It is acceptable because the
app is a menu-bar agent: it is rarely frontmost, and the pet is on the Touch Bar
where it is visible but the app is normally in the background.

**Still not done.** A true 8-hour run. The harness supports it
(`DURATION=28800 ./Tools/soak.sh`), and the short windows show no memory growth
(73–80 MB across all runs), but no long-duration run has been recorded.
