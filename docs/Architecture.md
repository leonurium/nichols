# Ultimate Bar — Architecture

Codename `nichols`. Display name injected from build config.

---

## 1. System shape

Ultimate Bar is a single-process, menu-bar agent (`.accessory` activation policy, `LSUIElement = true`). There is no main window. Three surfaces:

```
                ┌───────────────────────────────────────────┐
                │              Ultimate Bar.app             │
                │                                           │
  user types    │  ┌──────────┐   ┌────────────┐           │
  into popover ────▶│Popover   │──▶│  PetBrain  │──▶ net /  │
                │  └──────────┘   └────────────┘   on-device│
                │        │              │                   │
                │        │       ┌──────▼──────┐            │
                │        └──────▶│ PetSimulation│            │
                │               └──────┬──────┘            │
                │                      │ state               │
                │  ┌───────────────────▼──────┐            │
    touches  ◀────│ TouchBarPresenceStrategy │            │
   (hardware)   │  └───────────────────┬──────┘            │
                │                      │ renders            │
                │  ┌──────────┐  ┌─────▼──────┐            │
    settings ●──────│Settings  │  │ PetRenderer │           │
                │  └──────────┘  └────────────┘            │
                └───────────────────────────────────────────┘
                                 │
                        ┌────────▼─────────┐
                        │ StateStore (JSON) │
                        └───────────────────┘
```

Data flows one way: input → `AppModel` (a thin `@MainActor` adapter) → `AppReducer` capabilities → `PetState` → `Presenter` → renderers. The Touch Bar never mutates state directly; it emits actions that are sent through the store.

## 2. Module graph

State management is [The Composable Architecture](https://github.com/pointfreeco/swift-composable-architecture) (see ADR-014). Modules are grouped by **business capability**, never by feature screen and never by technical layer.

```
NicholsApp (executable)
 ├── NicholsKernel        shared value types + pure math, zero dependencies
 ├── NicholsNeeds         @Reducer — four-stat decay
 ├── NicholsFeeding       @Reducer — feed + poop scheduling
 ├── NicholsRest          @Reducer — sleep/wake + energy
 ├── NicholsMood          pure derivation, no effects
 ├── NicholsIdentity      name / species / personality
 ├── NicholsChat          @Reducer — conversation transcript
 ├── NicholsBrain         PetBrain adapters + @DependencyClient
 ├── NicholsRender        SwiftUI pet art (no TCA)
 └── NicholsTouchBar      AppKit adapter + bar composition (no TCA)
```

Dependency rule: **`NicholsKernel` knows nothing above it.** Capability reducers depend on kernel types only and on each other's *public* capability, never on the app or on AppKit. `NicholsRender` and `NicholsTouchBar` depend on kernel and render types; they do not import any reducer.

```
                 ┌──────────────┐
                 │ NicholsKernel│  (state, math, protocols)
                 └──────┬───────┘
        ┌───────┬───────┼────────┬─────────┬──────────┐
   NicholsNeeds  NicholsFeeding  NicholsRest  NicholsMood  NicholsIdentity
        └───────┴───────┴────────┴─────────┴──────────┘
                        │
              ┌─────────┴─────────┐
        NicholsChat          NicholsBrain
                        │
              ┌─────────┴──────────┐
        NicholsRender       NicholsTouchBar
                        │
                 ┌──────┴──────┐
                 │  NicholsApp │  composition root
                 └─────────────┘
```

### Why capability modules, not features

Grouping by feature (`PetFeature`, `SettingsFeature`, `OnboardingFeature`) would make each capability non-reusable and would put feeding logic behind a screen. Grouping by capability means:

- `NicholsFeeding` is usable from the Touch Bar, the menu popover, onboarding, and any future widget — the caller does not matter.
- Adding the prayer-times widget is a new module plus a registry entry, not a change to existing modules.
- A test of feeding never has to stand up a menu bar or a window.

### The composition helper

Capability reducers all reduce over the shared `PetState` (ADR-014). They are combined with a `combine` helper that threads one state value through each reducer in order:

```swift
// One action fans out to every capability that cares about it.
Reduce { state, action in
    .combine(
        Needs().reduce(into: &state, action: action),
        Feeding().reduce(into: &state, action: action),
        Rest().reduce(into: &state, action: action)
    )
}
```

`combine` also merges the effects returned by each reducer, so an async effect from `NicholsChat` and a synchronous mutation from `NicholsNeeds` coexist without ordering hazards.

**Verified.** This pattern was compiled and executed before being documented: one `.feed` action threaded through `Needs` and `Feeding` produced `satiety += 25` from one and `hygiene -= 5` from the other, in a single pass over one `PetState`. The shared-state approach works with TCA 1.26.2 on this toolchain.

## 3. Target layout

```
nichols/
├── Package.swift
├── Makefile
├── docs/
└── Sources/
    ├── NicholsKernel/                  zero-dependency foundation
    │   ├── PetState.swift              value type, Codable, schemaVersion
    │   ├── Balance.swift               all tunable constants
    │   ├── Species.swift
    │   ├── Personality.swift
    │   ├── Mood.swift                  pure derivation
    │   ├── PetIntent.swift
    │   ├── LineKey.swift
    │   ├── LinePool.swift              scripted lines, en + id
    │   └── Combine.swift               reduce over shared state + merge effects
    ├── NicholsNeeds/                   capability: four-stat decay
    │   ├── NeedsReducer.swift
    │   └── Decay.swift                 pure function of elapsed time
    ├── NicholsFeeding/                 capability: feeding + poop
    │   ├── FeedingReducer.swift
    │   └── PoopScheduler.swift
    ├── NicholsRest/                    capability: sleep/wake + energy
    │   └── RestReducer.swift
    ├── NicholsMood/                    pure derivation, no reducer
    │   └── MoodReducer.swift
    ├── NicholsIdentity/                capability: name/species/personality
    │   └── IdentityReducer.swift
    ├── NicholsChat/                    capability: conversation
    │   ├── ChatReducer.swift
    │   └── PersonaPrompt.swift
    ├── NicholsBrain/                   AI adapters + injected client
    │   ├── PetBrain.swift
    │   ├── BrainClient.swift           @DependencyClient
    │   ├── BrainResolver.swift
    │   ├── AppleOnDeviceBrain.swift    #if canImport(FoundationModels)
    │   ├── OpenAICompatibleBrain.swift
    │   ├── AnthropicBrain.swift
    │   ├── ScriptedBrain.swift
    │   └── Keychain.swift
    ├── NicholsRender/                  pet art, no TCA
    │   ├── PetCanvas.swift
    │   ├── PetParameters.swift
    │   ├── PoseResolver.swift
    │   └── AnimatedPet.swift
    ├── NicholsTouchBar/                AppKit adapter, no TCA
    │   ├── TouchBarClient.swift        @DependencyClient wrapping presence
    │   ├── PresenceStrategy.swift
    │   ├── TouchBarDetector.swift      DFR bridge, dlsym only
    │   ├── TouchBarFactory.swift
    │   └── PetBarView.swift
    └── NicholsApp/                     composition root
        ├── main.swift
        ├── AppDelegate.swift
        ├── AppFeature.swift            root @Reducer
        ├── AppStore.swift              Store wiring + persistence effect
        ├── MenuBar/
        ├── Settings/
        └── Onboarding/
```

### Injected dependencies

| Dependency | Replaces | Why it must be injectable |
| --- | --- | --- |
| `\.date` | `SystemTimeSource` | Decay is time-dependent; tests need fixed instants. |
| `\.persistence` | `StateStore` | Tests must not touch `~/Library/Application Support`. |
| `\.brain` | `BrainResolver` | Tests must not make network calls. |
| `\.keychain` | Keychain calls | Tests must not read the real Keychain. |
| `\.touchBar` | `TouchBarDetector` / presence | **The key one.** Persistent-bar behaviour becomes testable instead of eyeball-only. |
| `\.lines` | `LinePool` | Deterministic copy in snapshot tests. |

## 4. Migration plan

Behaviour-preserving, module by module, tests green at every step.

| Step | Move | Status |
| --- | --- | --- |
| 1 | `NicholsCore` → `NicholsKernel` (rename, no logic change) | ✅ done |
| 2 | Decay → `NicholsNeeds` reducer; tests converted to exhaustive `TestStore` | ✅ done |
| 3 | Feed + poop → `NicholsFeeding` reducer | ✅ done |
| 4 | Sleep/wake → `NicholsRest` reducer | ✅ done |
| 5 | Identity and play/clean → `NicholsIdentity`, `NicholsPlay` | ✅ done |
| 6 | `Simulator` deleted; mutations dispatched through `AppReducer`; presentation split into `Presenter` | ✅ done |
| 7 | AI → `NicholsBrain` with `@DependencyClient`; fake brain in tests | ✅ done |
| 8 | Touch Bar presence → `TouchBarClient`; drive `PetBarView` from store state | ✅ done |
| 9 | `AppModel` kept as a thin `@MainActor` adapter over `AppReducer` + clients | ✅ done (see note) |

### Note on step 9

`AppModel` was **not** deleted. It survives as a deliberately thin `@MainActor` adapter that owns three things reducers cannot: AppKit lifecycle, timers, and the `AppModelProtocol` surface the Touch Bar view observes. All pet-state mutation now goes through `AppReducer`; all copy, display decisions, AI calls, and Touch Bar presence come from injected clients. The 60-line mixed-purpose switch it used to contain is gone.

Deleting it entirely would mean putting `NSTimer` and `NSApplication` concerns inside a reducer, which ADR-014 explicitly rules out (per-frame and imperative boundaries).

### What changed in step 6

`Simulator.apply` fused two responsibilities: mutating state and deciding what to display. It is now split:

- **Mutation** lives in the capability reducers, composed by `AppReducer` (`Sources/NicholsAppFeature`). One action fans out through `CombineReducers`.
- **Presentation** lives in `Presenter` (`Sources/NicholsKernel/Presenter.swift`), a pure function from `(action, before, after)` to a `Reaction`. It has no dependencies and is unit-tested in isolation.

`AppModel.dispatch(_:)` is the only seam between them. This is what removed the 60-line switch that mixed feeding, playing, cleaning, and sleeping into one type.

### Verified at each step

- 48 tests pass, including cross-capability tests that only make sense once capabilities are composed (`testSleepThenAdvanceUsesSleepRegime`, `testFeedReachesFeedingWhileNeedsHandlesTheClock`).
- The universal bundle builds and launches.

## 5. Layout reference (historical)

The pre-TCA layout is kept in git history at `v0.0.1`. The current layout is above.

## 6. Data model

```swift
struct PetState: Codable, Equatable, Sendable {
    var schemaVersion: Int          // 1
    var name: String
    var species: Species            // .cat .dog .capybara
    var personality: Personality    // .lazy .hyper .grumpy .custom(String)
    var satiety: Double             // 0...100
    var energy: Double
    var hygiene: Double
    var happiness: Double
    var isSleeping: Bool
    var derivedTick: Date           // when stats were last computed
    var createdAt: Date             // "days together"
    var poop: [Poop]                // max 3
    var feedCountSincePoop: Int
    var lastInteraction: Date
}

struct Poop: Codable, Equatable, Sendable, Identifiable {
    var id: UUID
    var createdAt: Date
}
```

Invariants:
- All stats clamped to `0...100` after every transition.
- `derivedTick` is always the wall-clock instant the stats were last brought forward.
- `poop.count <= 3`.
- Decoding is total: unknown `species`/`personality` values fall back to defaults rather than throwing (a corrupt enum must not delete a user's pet).

## 6. Simulation

### 5.1 Decay as a function of elapsed time

```swift
enum Decay {
    static func advance(_ s: inout PetState, to now: Date) {
        let elapsed = min(max(now.timeIntervalSince(s.derivedTick), 0), Balance.maxCatchUp)
        guard elapsed > 0 else { return }
        let hours = elapsed / 3600
        let sleepFactor = s.isSleeping ? Balance.sleepDecayFactor : 1
        s.satiety   -= Balance.satietyPerHour * hours * sleepFactor
        s.hygiene   -= (Balance.hygienePerHour + Double(s.poop.count) * Balance.hygienePerPoopPerHour) * hours
        s.energy    += (s.isSleeping ? Balance.energyRecoveryPerHour : -Balance.energyPerHour) * hours
        s.happiness -= Balance.happinessPerHour * hours
        s.derivedTick = now
        s.clamp()
    }
}
```

Properties that matter:
- **Idempotent-ish and monotonic.** Calling `advance(to:)` with the same `now` twice changes nothing.
- **Offline catch-up is free.** Quit for 10 hours → one call on launch.
- **Neglect is capped.** `Balance.maxCatchUp = 72 * 3600`. Beyond that the pet has forgiven you.
- **Sleep is modeled explicitly.** Energy *rises* while sleeping; the other stats decay slower.

### 5.2 Intents

Interactions are values, applied through one funnel so every action is loggable and testable:

```swift
enum PetIntent { case feed, play, clean, sleep, wake, talk, poke, removePoop(UUID) }

func apply(_ intent: PetIntent, to s: inout PetState, at now: Date) -> Reaction
```

`Reaction` carries the visual pose, the bubble text source (`.scripted(key)` or `.modelInput(String)`), and whether a model call is permitted. Rendering never invents state.

### 5.3 Mood derivation (pure)

```swift
enum Mood { case happy, content, hungry, sleepy, dirty, lonely, critical }
static func derive(_ s: PetState) -> Mood   // priority: critical → hungry/sleepy/dirty → lonely → content/happy
```

Mood drives pose and the scripted line pool only.

## 7. Touch Bar layer

### 6.1 Presence strategies

```swift
protocol TouchBarPresenceStrategy: AnyObject {
    func activate(model: AppModel)
    func deactivate()
    var isAvailable: Bool { get }
}
```

| Strategy | Build | Behavior | API |
| --- | --- | --- | --- |
| `ControlStripPresence` | Direct (default) | Pet + actions stay resident on the bar regardless of frontmost app | `DFRElementSetControlStripPresenceForIdentifier`, `NSTouchBarItem.addSystemTrayItem` (class method, verified present) |
| `AppOwnedTouchBar` | Direct fallback + MAS | Bar appears when the app is active | `NSApplication.shared.touchBar` / `NSTouchBarProvider` |
| `Disabled` | No Touch Bar | Nothing rendered; app shows explanation window | — |

Selection at launch:

```
does DFRGetStatus() indicate hardware? ── no ──▶ Disabled (+ explain window)
        │ yes
can we resolve private symbols & build is Direct? ── yes ──▶ ControlStripPresence
        │ no
        └──────────────────────────────────────────────▶ AppOwnedTouchBar
```

**Private API containment.** `PrivateDFR.swift` is the *only* file that touches DFR symbols. It resolves them with `dlopen`/`dlsym` and exposes typed function pointers; if any is missing it reports `isAvailable = false`. No `@_silgen_name`, no direct link against `DFRFoundation`, no private headers — so the MAS build provably contains no private references (the module is excluded at compile time with `#if NICHOLS_PRIVATE_TOUCHBAR`).

### 6.2 Touch Bar item composition

The bar (1085 × 30 pt) is partitioned:

```
┌────────────┬──────────────────────────────────┬───────────────┐
│  PET       │  BUBBLE (speech / status)        │  ACTIONS      │
│  ~200 pt   │  flexible, truncating            │  5 × ~52 pt   │
└────────────┴──────────────────────────────────┴───────────────┘
```

- Pet area: `NSView` hosting `PetCanvas` (SwiftUI `NSHostingView`).
- Bubble: single-line, middle-truncated, never more than one at a time; chunking lives in the presenter.
- Actions: `NSTouchBarItem` with a template glyph + label; disabled states reflect availability (e.g. Play disabled when energy < 15).
- All items declare `visibilityPriority = .high` for the pet and `.normal` for actions so the pet survives overflow in the customization palette.

### 6.3 Frame budget

- Pet animation: `CADisplayLink`-equivalent driven at 15 fps via a `Timer` on the main run loop in `.common` mode, or `TimelineView(.animation(minimumInterval: 1/15))`. Prefer `TimelineView` — it pauses when the bar is not visible.
- Never render in `draw(_:)` with per-frame allocations; paths are built once per pose-change and interpolated.

## 8. AI layer

### 7.1 Protocol

```swift
protocol PetBrain: Sendable {
    var kind: BrainKind { get }
    func availability() async -> BrainAvailability
    func reply(to userText: String, context: PetContext) async throws -> [String]  // bubbles
}
```

`[String]` (not a single string) forces adapters to own chunking for the 1085 pt bar.

### 7.2 Resolution order

```swift
enum BrainResolver {
    static func resolve(preferences: AIPreferences, keychain: Keychain) async -> PetBrain {
        // 1. Apple on-device, if #available(macOS 26) && SystemLanguageModel.default.isAvailable
        // 2. User's configured provider (OpenAI-compatible or Anthropic), if key present
        // 3. ScriptedBrain (always succeeds; lines only, no conversation)
    }
}
```

Availability is re-evaluated per call, not cached, because Apple Intelligence can be toggled by the user at runtime.

### 7.3 Apple on-device adapter

```swift
#if canImport(FoundationModels)
@_weakLinked import FoundationModels

actor AppleOnDeviceBrain: PetBrain {
    func availability() async -> BrainAvailability {
        guard #available(macOS 26.0, *) else { return .unavailable }
        switch SystemLanguageModel.default.availability {
        case .available: return .available
        case .unavailable(let reason): return .unavailable(reason)
        }
    }
}
#endif
```

Verified: weak-linked at a macOS 13 deployment target, with no hard runtime dependency.

### 7.4 Cloud adapters

- `OpenAICompatibleBrain`: `POST {baseURL}/chat/completions`, `messages: [{role, content}]`, `max_tokens: 120`, `temperature: 0.9`. Works with OpenAI, Groq, OpenRouter, DeepSeek, Ollama (`http://localhost:11434/v1`), LM Studio.
- `AnthropicBrain`: `POST https://api.anthropic.com/v1/messages`, `anthropic-version: 2023-06-01`, `max_tokens: 120`.
- Both share `PersonaPrompt`:
  - species + name + personality + current stats + current mood
  - "You are {name}, a {species}. Reply in at most 2 short sentences, under 140 characters total. Match the user's language. Never mention being an AI or a language model."
  - Deliberately caps length because the bubble is one line on a 1085 pt bar.
- Timeout 12 s; one retry on transport failure only; never retry on 4xx.

### 7.5 Keys

Keychain item: `kSecClassGenericPassword`, service `app.ultimatebar.mac.ai`, account = provider id. Accessible `kSecAttrAccessibleAfterFirstUnlock` so the pet works after login without unlocking Keychain UI prompts.

## 9. Persistence

Location: `~/Library/Application Support/app.ultimatebar.mac/pet.json`

Write policy:
- On every state-mutating intent.
- Heartbeat every 60 s while running (so a `kill -9` loses ≤ 60 s).
- On `applicationWillTerminate` and on `NSWorkspace.willSleepNotification`.

Atomic write: encode → write to `pet.json.tmp` → `fsync` → `rename`. Directory created with `0o700`.

Migration: `schemaVersion` switch; each migration is a pure `Data`-level transform tested against a fixture. Unknown future versions are refused with a backup copy kept (never destroyed).

## 10. Concurrency & lifecycle

- `@MainActor` for all UI, Touch Bar, and `AppModel`.
- Simulation runs on the main actor (it is cheap: a few dozen floating point operations per call).
- `PetBrain` calls are `async` and hop off the main actor inside adapters; results return to the main actor.
- `AppModel` is a single `@Observable` object; Touch Bar views observe it via `withObservationTracking` or SwiftUI hosting.
- Agent has no `NSWindow` at launch; `NSApp.setActivationPolicy(.accessory)`.
- Sleep/wake: on wake, `Decay.advance(to: .now)` before the first render, so the pet never shows stale stats.

## 11. Error handling

| Failure | Behavior |
| --- | --- |
| No Touch Bar | Explanation window, pet runtime stopped, no crash |
| Private symbols missing | Downgrade to `AppOwnedTouchBar`, one log line, no user-visible error |
| Corrupt `pet.json` | Back up to `pet.json.corrupt-<ts>`, start fresh, tell user once |
| AI network error | Pet says a scripted "I'm sleepy, ask me later" line; error surfaced in popover |
| AI key missing/invalid | Scripted mode; settings pane shows the exact state |
| Animation/render failure | Static fallback frame |

Guiding rule: **the pet must always be on screen.** Every subsystem's failure mode is degradation, not disappearance.

## 12. Testing strategy

- `NicholsCore`: pure unit tests — decay math across DST/sleep/quit, intent clipping, mood priority, migration fixtures, JSON round-trip with corrupt enums.
- `NicholsAI`: adapter tests against a stub `URLProtocol`; persona prompt snapshot tests; `BrainResolver` order tests using injected availability.
- `NicholsPet`: pose interpolation is pure; snapshot tests of composed paths at 1x/2x into PNG for review.
- `NicholsTouchBar`: `TouchBarDetector` against injected DFR status; item composition without hardware (headless `NSTouchBar` construction is fine).
- Manual matrix: M1 Touch Bar, 2017 Intel Touch Bar (or VM), macOS 13 and macOS 26, on-device available and unavailable.

## 13. Build & release pipeline (Makefile targets)

| Target | Does |
| --- | --- |
| `make bootstrap` | Generates `build/Info.plist` from the template (brand, bundle id, version) |
| `make l10n` | Compiles `Packaging/Localizable.xcstrings` into `en.lproj` / `id.lproj` (ADR-020) |
| `make build` | Builds arm64 and x86_64 **separately**, then `lipo -create` (ADR-015) |
| `make universal` | Prints the path of the combined universal binary |
| `make verify` | Asserts: universal arch, `FoundationModels` weak-linked, **no DFR linkage**, no private symbols imported |
| `make bundle` | Assembles `Ultimate Bar.app` (binary, Info.plist, icon, `.lproj`) |
| `make mas-bundle` | App Store variant with the private strategy compiled out |
| `make preflight` | Checks identity + notary profile **before** a long build |
| `make check-identity` | Fails fast if `SIGN_IDENTITY` is unset or absent from the keychain |
| `make sign` | `codesign --options runtime --timestamp`, **no `--deep`** (ADR-018) |
| `make notarize` | zip → `notarytool submit --wait` → `stapler staple` → `spctl` assess |
| `make dmg` | Builds the DMG from the **stapled** app, then signs, notarizes and staples **the DMG too** |
| `make release` | `dmg`, i.e. the full distributable path in one command |
| `make sign-adhoc` | Ad-hoc signature for local runs; not distributable |
| `make run` | bundle + open |
| `make test` | `swift test` |
| `make clean` | Removes `.build` and `build` |

`make verify` enforces the invariants that matter and fails the build if any regress:
`lipo -info` must report `x86_64 arm64`, `otool -L` must show `FoundationModels` as
**weak** (or Intel/macOS 13 cannot launch), and the binary must contain **no
`DFRFoundation` load command and no private symbol imports** so the App Store build
stays clean.

Soak measurement is a separate tool rather than a make target, because it needs a
running app: `DURATION=300 ./Tools/soak.sh` (see PRD §17).

## 14. Extensibility: what exists today, and what does not

**Status: the multi-widget seam does not exist yet.** An earlier version of this
document described a `TouchBarWidget` protocol and a `WidgetRegistry` as if they
were implemented. They are not — `grep`ing `Sources/` for either name returns
nothing. Recording that plainly rather than leaving a design sketch that reads like
a description of the code.

### The seam that does exist: capabilities

The real, working extensibility point is TCA reducer composition (ADR-014, ADR-019).
Each business capability is a module with a pure logic function and a reducer:

```
NicholsNeeds    NicholsFeeding   NicholsRest
NicholsIdentity NicholsPlay
        └──────── AppReducer.apply() ────────┘
```

Adding behaviour to the **pet** means a new `XLogic` + `X` reducer + one line in
`AppReducer.apply`. That seam is proven by the existing five capabilities and their
per-module test suites.

### The seam that is designed: widgets on the bar itself

Reusing the bar for *non-pet* content — prayer times, clock, lyrics — needs
something the current code does not provide. The intended shape:

```swift
protocol TouchBarWidget {
    var id: String { get }                 // "pet", "clock", "prayer", "lyrics"
    var defaultWidth: CGFloat { get }      // points, sum ≤ 1085 for 13" width
    func makeView() -> NSView
}
```

`TouchBarPresenceStrategy` would compose enabled widgets left-to-right via a
registry, and adding a widget would be a module plus a settings toggle. This is
PRD roadmap item 1.1 and is **not started**.

### Two constraints any future widget inherits

Both are measured facts, not opinions (PRD §17):

1. **The bar is 1085 × 30 pt** on 13" models. Three widgets must share that, so each
   needs a declared width budget.
2. **A running SwiftUI animation timeline costs ~7% CPU regardless of frame rate.**
   Our drawing is 0.06 ms/frame. So animation must be gated on visibility, which is
   what `AnimatedPet.shouldAnimate` does. Any animated widget needs the same gate or
   it will violate the 3% budget.

## 15. Security notes

- No `NSPasteboard` reads, no accessibility APIs, no screen capture, no keystroke monitoring.
- Outbound requests only to a user-configured host; the app must reject `http://` for non-localhost hosts.
- API keys: Keychain only. Logging layer redacts any string matching the configured key.
- MAS build: sandboxed, `com.apple.security.network.client` only; keys still in Keychain.
