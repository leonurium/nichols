# Ultimate Bar

A pet that lives on your MacBook's Touch Bar.

Codename: `nichols`. The user-facing name is **Ultimate Bar** and lives in exactly one place (`Sources/NicholsCore/Brand.swift`) so rebranding is a one-line change.

**Status: v0.0.1 — pet feature complete, not yet signed/notarized.**

## Requirements

- A Mac with a Touch Bar (MacBook Pro 2016–2019, or the M1 13″ `MacBookPro17,1`)
- macOS 13 Ventura or later
- Xcode 26 / Swift 6 toolchain to build

If the Mac has no Touch Bar, the app shows an explanatory window and does not start.

## Build

```bash
make bootstrap   # generates build/Info.plist from the template
make build       # universal (arm64 + x86_64) release build
make bundle      # assembles "build/Ultimate Bar.app"
make run         # bundle and launch
make test        # 31 unit tests over the simulation and persistence
```

Verify the universal build and weak AI linkage:

```bash
make verify
# Architectures in the fat file: ... x86_64 arm64
# FoundationModels.framework ... (weak)
```

## Sign and notarize

```bash
make preflight SIGN_IDENTITY="Developer ID Application: Your Name (TEAMID)"
make release   SIGN_IDENTITY="..." NOTARY_PROFILE="nichols-notary"
```

`preflight` checks the certificate and notary profile before a long build. `release`
signs, notarizes, staples, and produces a signed DMG. Requires an Apple Developer
Program membership.

> **Status: signed and notarized.** `make release` produces a Gatekeeper-accepted
> DMG (`source=Notarized Developer ID`). See `docs/RELEASE.md` for the runbook.

## App Store variant

```bash
make mas-bundle
```

Private Touch Bar APIs are compiled out via `-DNICHOLS_PRIVATE_TOUCHBAR` (on by default for direct builds). The MAS variant only shows the pet while the app is frontmost.

## Generating the app icon

```bash
swift Packaging/generate-icon.swift Packaging/AppIcon.iconset
iconutil -c icns Packaging/AppIcon.iconset -o Packaging/AppIcon.icns
```

## Rendering previews without hardware

```bash
swift run SnapshotTool build/previews
```

Writes per-species pose strips, a species legend at true bar scale, and a rendered bar composition to `build/previews/`.

## What works in v0.0.1

- Cat, dog, and capybara drawn as vector paths, with idle breathing, blinking, and tail motion
- Persistent stats (satiety, energy, hygiene, happiness) that decay in real time and while the app is closed
- Feed, Play, Clean, Sleep, Talk from the Touch Bar; poop appears and must be cleaned
- Named pet with Lazy / Hyper / Grumpy / Custom personality
- AI conversation: Apple on-device (Apple silicon, macOS 26) → your own key (OpenAI-compatible or Anthropic) → scripted lines
- English and Bahasa Indonesia line pools; the AI replies in your language
- Menu bar popover with stats and chat; Settings window with Pet, AI, General, About tabs
- Atomic JSON state in `~/Library/Application Support/com.leonurium.nichols/pet.json`

## Architecture

State management uses [The Composable Architecture](https://github.com/pointfreeco/swift-composable-architecture), with modules grouped by **business capability** rather than by feature screen. See `docs/Architecture.md`, ADR-014, and ADR-016.

```
NicholsKernel       zero-dependency types, pure math, Presenter
NicholsNeeds        @Reducer: four-stat decay
NicholsFeeding      @Reducer: feed + poop scheduling
NicholsRest         @Reducer: sleep/wake
NicholsIdentity     @Reducer: name/species/personality
NicholsPlay         @Reducer: play, clean, remove poop
NicholsAppFeature   AppReducer: CombineReducers over the above
NicholsBrain        AI adapters behind BrainClient (@DependencyClient)
NicholsRender       pet art (deliberately not a reducer — 15 fps local animation)
NicholsTouchBar     presence behind TouchBarClient (@DependencyClient)
NicholsApp          composition root
```

One action fans out to every capability that cares about it. `.feed` raises satiety through `Feeding` while `Needs` keeps the clock honest; `.sleep` flips a flag through `Rest` and changes the decay regime through `Needs`.

Two boundaries are deliberate: per-frame animation never goes through the store, and the private Touch Bar layer stays an imperative AppKit adapter wrapped in a dependency. Both are recorded in ADR-014.

**The Touch Bar presence path is now testable.** `TouchBarClient` reports its strategy, and `describeStrategy()` distinguishes a persistent Control Strip build from an App Store build:

| Build | persistent presence |
| --- | --- |
| `-DNICHOLS_PRIVATE_TOUCHBAR` (Makefile default) | `true` — "control strip (persistent)" |
| unset, App Store shape | `false` — "app-owned (App Store build)" |

Note that `swift run` alone does **not** set the flag; only `make build` does.

Private Touch Bar APIs are confined to `TouchBarDetector.swift` and resolved with `dlsym`, never linked directly — verified by `nm` and `otool -L` showing zero `DFRFoundation` linkage and no private symbols in the import table.

## Docs

- `docs/PRD.md` — product requirements
- `docs/Architecture.md` — module layout, state model, build pipeline
- `docs/design.md` — Touch Bar layout, pet art, interaction, settings
- `docs/DECISIONS.md` — ADRs with the evidence behind each call

## Localization

The app UI ships in **English** and **Bahasa Indonesia**; both are complete, not machine-translated.

`Packaging/Localizable.xcstrings` is the source of truth. `make l10n` compiles it with
`xcstringstool` into `en.lproj` / `id.lproj`, which `make bundle` copies into the app.
SwiftPM cannot do this itself — it copies `.xcstrings` verbatim and macOS cannot read
that at runtime (ADR-020).

`CatalogTests` enforces that every key exists in both languages, that format
specifiers match, and that nothing is half-translated.

Interface language is chosen in Settings → General; it applies after restart, because
AppKit cannot change a running process's language. The pet's conversation language is
separate, set on the AI tab.

## AI modes

Settings offers three choices, nothing technical up front:

| Mode | Costs | Needs |
| --- | --- | --- |
| **On-device** | free, offline | Apple silicon + macOS 26 |
| **Ultimate Bar Cloud** | free tier, 40 msgs/day | nothing |
| **Your own key** | your provider bill | an API key |

Provider/model fields appear only for "your own key". The cloud mode is hidden until
a proxy is deployed — set `Brand.cloudProxyURL`. See [docs/PROMO_PROXY.md](docs/PROMO_PROXY.md).

## Known gaps in v0.0.1

- Promo proxy is **deployed** at `https://ultimate-bar-proxy.lool.workers.dev`; measure reliability before scaling
- Clock, prayer times, and Spotify lyrics widgets are not implemented. **No `TouchBarWidget` protocol exists yet** — Architecture §14 describes the intended design only; the working seam today is TCA `CombineReducers` over capabilities.
- **Signed and notarized.** `build/Ultimate Bar-0.0.1.dmg` is accepted by Gatekeeper (`source=Notarized Developer ID`). See `docs/RELEASE.md`.
- No auto-updater
