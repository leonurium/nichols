# Decision Records

Short ADRs. Each records what was chosen, what was rejected, and the evidence behind it. Evidence was gathered on the development machine: `MacBookPro17,1` (M1 13″ MacBook Pro, Touch Bar), macOS 26.2, Xcode 26.1.1, Swift 6.2.1.

---

## ADR-011 — AppKit lifecycle, not a SwiftUI `App` scene

**Decision.** `main.swift` bootstraps `NSApplication` with an `AppDelegate`. Settings are hosted by an explicit `SettingsWindowController`.

**Why.** The app is a menu bar agent with no windows at launch. A SwiftUI `App` scene implies a `WindowGroup`/`Settings` scene and lifecycle that fights that model; more concretely, `showSettingsWindow:` only exists for SwiftUI `Settings` scenes, so selecting ⌘, against an AppKit lifecycle silently does nothing. An explicit controller gives deterministic one-window behaviour and lets ⌘, work from both the menu and the popover.

**Verified.** The bug was real: the first implementation posted `showSettingsWindow:` and no window ever opened. Replaced with `SettingsWindowController`.

---

## ADR-012 — `ModelObserver` shim for the Touch Bar views

**Decision.** `PetBarView` observes a `ModelObserver` (a real `ObservableObject`) that forwards `AppModelProtocol.objectWillChange`.

**Why.** A Swift existential (`any AppModelProtocol`) cannot satisfy `@ObservedObject`'s `ObservableObject` requirement on macOS 13. Making the protocol inherit `ObservableObject` fails to compile; using `@Observable` is macOS 14+. The shim keeps the UI module free of the app module while giving SwiftUI something concrete to observe.

---

## ADR-013 — Pet art is drawn in a fixed 32 × 24 design space

**Decision.** Every species draws in a 32 × 24 unit coordinate space, then a single transform fits it to the canvas.

**Why.** The first implementation mixed canvas pixels with point values and produced amorphous blobs — the head and body overlapped almost entirely and the silhouettes were unreadable at 24 pt. Fixed design units make proportions explicit, keep line widths consistent, and make the `PetCanvas` reusable at any size (Touch Bar, settings preview, onboarding). The acceptance test from `design.md` — each species identifiable as a pure silhouette — now passes; see `build/previews/species-legend.png`.

---

## ADR-014 — Adopt The Composable Architecture, grouped by capability

**Decision.** State management moves to TCA (`swift-composable-architecture` 1.26.x). Modules are grouped by **business capability** (`NicholsNeeds`, `NicholsFeeding`, `NicholsRest`, `NicholsMood`, `NicholsBrain`, `NicholsChat`), not by feature screen and not by technical layer. Capability reducers **share one `PetState`** rather than owning separate slices.

**Measured, not assumed** (on `MacBookPro17,1`, Swift 6.2.1, macOS 13 deployment target):

| Fact | Result |
| --- | --- |
| TCA 1.26.2 builds on this toolchain | ✓ (its `Package.swift` declares tools 6.4, but it resolves and compiles) |
| macOS 13 floor with `@ObservableState` | ✓ via `swift-perception` backport |
| `TestStore` exhaustive testing | ✓ verified with a real reducer |
| Transitive packages | 14, including `swift-syntax` |
| Cold build | ~505 s (vs 12.8 s for the current dependency-free app) |
| Debug probe binary | ~9.9 MB (vs 2.7 MB current) |

The cost is real and accepted. The deciding factors:

1. **`@Dependency` is the actual prize, not the reducers.** It makes the clock, Keychain, `URLSession`, the AI brain, and — most importantly — the **private DFR / Control Strip layer** injectable. The persistent-bar behaviour was previously only eyeball-verifiable; it becomes a testable dependency. That closes the one gap left open by v0.0.1.
2. **Exhaustive `TestStore`.** A test cannot compile unless it asserts every state mutation, which is stronger than the current hand-written assertions.
3. **Widget composition.** Prayer times, lyrics, and clock become independent reducers composed into the bar, which is the whole point of the roadmap.

**Rejected.** "Reducers without TCA" (would have delivered grouping but not dependency injection or exhaustive tests), "defer migration" (pay the restructure twice).

**Non-negotiable boundaries:**

- **Per-frame animation stays out of TCA.** The pet renders at 15 fps from a pure function of time (`TimelineView` → `PetParameters` → `Canvas`). The store owns *pose and mood*; the renderer interpolates locally. Routing 15 store actions per second would be pure overhead.
- **AppKit presence stays an imperative adapter.** `NSTouchBar` and DFR are an object graph, not a reducer. They are wrapped in a `@DependencyClient`; they are not modelled as effects.

**Why shared-state capabilities, not slice-owning children.** TCA conventionally gives each child reducer its own slice. But `feed` mutates `satiety` *and* `hygiene` (poop scheduling) in one action. Slicing would force every cross-cutting mutation through parent coordination — ceremony with no benefit for a single-pet domain. Capability reducers therefore all reduce over `PetState` and are composed with a small `combine` helper. This is the deliberate deviation from TCA idiom, recorded here so it is not mistaken for an oversight.

**Correction after implementation.** The custom `combine` helper described in the first draft was deleted: TCA already ships `CombineReducers`, which composes reducers that share both `State` and `Action`. Because every capability reducer uses `State = PetState` and `Action = AppAction`, the built-in does exactly what was wanted. Writing a bespoke helper would have been duplicate machinery.

To make that work, `AppAction` — the shared action vocabulary — lives in `NicholsKernel`. It is a pure enum and needs no TCA import, which preserves the kernel's zero-dependency rule.

---

## ADR-015 — Build each architecture separately and combine with `lipo`

**Decision.** `make build` runs `swift build --arch arm64` and `swift build --arch x86_64` as two separate invocations, then `lipo -create`s the two binaries into one universal executable.

**Why.** Adding TCA broke the original one-shot universal build. SwiftPM's multi-arch mode (`swift build --arch arm64 --arch x86_64`) fails to resolve external macro plugins:

```
error: external macro implementation type
'ComposableArchitectureMacros.ReducerMacro' could not be found for macro 'Reducer()'
plugin for module 'ComposableArchitectureMacros' not found
```

Single-architecture builds resolve the plugin correctly. Both `--arch arm64` and `--arch x86_64` release builds succeed independently (203 s and 179 s respectively), so the per-arch approach is verified rather than theoretical, and the resulting bundle is confirmed `x86_64 arm64` by `lipo -info`.

**Cost.** Two builds instead of one, so the release pipeline is slower. Acceptable: the release path already runs a full code-sign and notarize afterwards.

**Rejected.** Dropping universal binaries (would abandon every Intel user, which is half the premise of this app), and removing TCA (rejected in ADR-014).

---

## ADR-001 — Distribution: Direct-first, MAS as a additive variant

**Decision.** One codebase, two build configurations. Direct/notarized is primary and gets the persistent control-strip widget. MAS is sandboxed, public-API-only, frontmost-only.

**Why not MAS only.** A persistent Touch Bar presence requires either
- a control-strip item registered via `DFRElementSetControlStripPresenceForIdentifier` (private), or
- `NSTouchBarItem.addSystemTrayItem:`, which exists but is **absent from the public SDK headers** — verified: `class_getClassMethod(NSTouchBarItem, @selector(addSystemTrayItem:)) != nil`, and no match in the macOS 26 SDK headers.

Both are incompatible with App Store review. A MAS-only product is a pet that vanishes the moment another app is focused — not the product described in the PRD.

**Also verified.** Apple's own AppKit logs `[AppKit:TouchBar] Received DFR status change … status = 0x1`, confirming DFRElement-style presence is still live on macOS 26.

**Rejected.** "MAS only" (weak product), "Unsigned local build" (not distributable), "Both as equals" (doubles the test surface for v1).

---

## ADR-002 — Build system: SPM + Makefile, not an `.xcodeproj`

**Decision.** `Package.swift` with four library targets + one executable target; a `Makefile` assembles the `.app` bundle, generates `Info.plist` from a template with brand substitution, builds universal, signs, and notarizes.

**Why.** A hand-written `.xcodeproj` is a large, merge-hostile XML blob that no reviewer reads. SPM keeps the dependency graph in one declfile. Universal builds via `swift build --arch arm64 --arch x86_64` are one command.

**Cost.** No Xcode GUI run/debug button by default; we accept `make run` and optionally an Xcode scheme later if needed.

---

## ADR-003 — Touch Bar presence is a strategy, not a call site

**Decision.** `protocol TouchBarPresenceStrategy { func activate(); func deactivate() }` with three implementations:

1. `ControlStripPresence` — private DFR/`addSystemTrayItem`, gated by `#if NICHOLS_PRIVATE_TOUCHBAR`.
2. `AppOwnedTouchBar` — `NSApplication.touchBar` custom provider, always available, frontmost-only.
3. `Disabled` — used when no Touch Bar is detected.

**Why.** The private path may break on any OS update, and MAS forbids it. Isolating it means the app degrades instead of failing, and one compile flag flips products.

**Runtime safety.** All private symbols resolved with `dlsym`/`respondsToSelector` at runtime; absence → fall back to `AppOwnedTouchBar`. No `@available`-free direct linking to private frameworks.

---

## ADR-004 — AI: on-device first, BYOK second, scripted third

**Decision.** `PetBrain` protocol with adapters `AppleOnDeviceBrain`, `OpenAICompatibleBrain`, `AnthropicBrain`, `ScriptedBrain`. Resolution order is fixed by a `BrainResolver` that checks availability at call time.

**Evidence.** `FoundationModels` is `@available(macOS 26.0, *)` on iOS 26/macOS 26/visionOS 26 only; `SystemLanguageModel.default.availability` returns `.available` or `.unavailable(reason:)` with reasons `deviceNotEligible`, `appleIntelligenceNotEnabled`, `modelNotReady`. Therefore on-device AI is unavailable on **all** Intel Macs and most of the current installed base. A hard dependency would make the app mute for the majority.

**Weak linking verified.** `@_weakLinked import FoundationModels` compiled against `-target arm64-apple-macos13.0` produced a binary with `FoundationModels.framework ... (weak)`. So the framework can be used when present, at a macOS 13 deployment target.

**Rejected.** On-device only (mute on Intel), cloud only (no offline/private story, one code path is a false economy).

---

## ADR-005 — No client-embedded "free key"; promo keys need a proxy

**Decision.** v1 ships BYOK + on-device. A promo/free tier is Phase 1.3, implemented as a rate-limited HTTP proxy that holds the real key server-side.

**Why.** Any API key shipped inside a client binary is extractable with `strings` in under a minute. Embedding one is not an option. The proxy is a separate deliverable with its own repo, auth, quota accounting, and abuse controls.

---

## ADR-006 — Persistence: versioned JSON, not SwiftData/Core Data

**Decision.** Plain `Codable` snapshot written atomically to Application Support; `schemaVersion` field with forward migrations.

**Why.** The state is ~1 KB of scalars and a short poop/event log. SwiftData requires macOS 14 and adds a large framework dependency for zero benefit. JSON is trivially inspectable when debugging a live pet.

**Atomicity.** Write to temp file in the same directory, `fsync`, `rename`. A crash mid-write leaves the previous snapshot intact.

---

## ADR-007 — Statistics by continuous decay, not tick accumulation

**Decision.** Stats are functions of elapsed monotonic time between writes, not incremented per timer tick. A 60 s heartbeat re-persists; rendering reads derived values.

**Why.** Tick accumulation breaks when the Mac sleeps, the app is quit, or the timer is coalesced by macOS (App Nap). Elapsed-time decay makes offline catch-up correct by construction and idempotent.

**App Nap.** The agent declares `NSProcessInfo.ActivityOptions.userInitiated` only while the control strip is visible, and otherwise accepts coalescing; the simulation does not depend on tick frequency.

---

## ADR-008 — Vector pet art, drawn in code

**Decision.** Each species is a set of `Path`s in `NicholsPet`, composed of parametric parts (body, head, ears, eyes, limbs, tail) so poses are interpolations rather than separate assets.

**Why.** No art pipeline, no asset bundling, perfect 2× crispness at 2170×60, tiny binary, animation = property interpolation. Maleable per personality (Hyper = faster, larger amplitude).

**Rejected.** PNG sprite sheets (blocked on art, heavy), emoji (no pose states, looks cheap).

---

## ADR-009 — Reactive-only AI, scripted idle lines

**Decision.** No background model calls. Needs and moods are voiced from a bundled scripted line pool (`Lines/en.json`, `Lines/id.json`); the model is only called on user-initiated chat or pet tap while a chat is open.

**Why.** Unpredictable token spend with a user's own key is a support and trust problem. Scripted lines give the "alive" feeling at zero cost, and model calls feel special.

---

## ADR-010 — English + Indonesian from v1, via String Catalog

**Decision.** All strings in `Localizable.xcstrings`; `en` and `id` complete; AI persona prompt receives the detected locale and is instructed to reply in kind.

**Why.** The user's audience is Indonesian; retrofitting localization after a v1 with inline literals is a mechanical rewrite with high regression risk.

---

## ADR-016 — Capabilities compose via `CombineReducers`; presentation is separate

**Decision.** Capability reducers declare `State = PetState` and `Action = AppAction` and are composed with TCA's built-in `CombineReducers`. State mutation and display decisions are separate concerns: `Presenter` is a pure function from `(action, before, after)` to a `Reaction`.

**Why the built-in, not a custom helper.** A custom combine helper was written first and then deleted after reading TCA's source: `CombineReducers` already composes reducers that share both `State` and `Action`, which is exactly the shape of every capability here. The only prerequisite was a shared action vocabulary, so `AppAction` moved into `NicholsKernel` — a pure enum, no TCA import, preserving the kernel's zero-dependency rule.

**Why presentation was extracted.** The old `Simulator.apply` both mutated state and decided what the pet should display in one 60-line switch, with feeding, playing, cleaning, and sleeping interleaved. Splitting them means:

- capability reducers own mutation and are tested exhaustively with `TestStore` per capability;
- `Presenter` owns display and is tested as a pure function, with no store at all.

`AppModel.dispatch(_:)` is the single seam between the two.

**Verified by composition tests that could not exist before.** `testSleepThenAdvanceUsesSleepRegime` sends `.sleep` (handled by `Rest`) and then `.advance` (handled by `Needs`) through the same store, proving the capabilities genuinely share one `PetState`. That is the behaviour that made slice-owning children the wrong shape for this domain.

---

## ADR-017 — The Touch Bar presence layer is now an injectable dependency

**Decision.** Hardware detection and presence strategy live behind `TouchBarClient`, a `@DependencyClient`. `PresenceSelector.isPrivatePathUsable` is a separate queryable property rather than logic buried inside `make()`.

**Why this was the point of adopting TCA at all.** At the end of v0.0.1, "does the pet persist on the Control Strip?" was the one claim that could only be checked by looking at the physical bar — the display was asleep during automated testing and screen captures came back black. With the layer injected, the answer is an assertion.

**Verified on the development machine** (`MacBookPro17,1`), by running the client directly rather than reasoning about it:

| Build flag | `isAvailable()` | `supportsPersistentPresence()` | `describeStrategy()` |
| --- | --- | --- | --- |
| `-DNICHOLS_PRIVATE_TOUCHBAR` | `true` | **`true`** | `control strip (persistent)` |
| (unset, App Store shape) | `true` | `false` | `app-owned (App Store build)` |

This confirms the persistent presence path is genuinely available on macOS 26, and that the App Store build correctly refuses to claim it.

**Note.** `swift run` does **not** pass `-DNICHOLS_PRIVATE_TOUCHBAR`; only the `Makefile` sets it. A developer running the app from SwiftPM alone will silently get the App Store shape. That is now observable through `describeStrategy()` instead of being invisible.

**Actor isolation.** `ControlStripPresence.isSupported` touches AppKit state, so `isPrivatePathUsable` is `@MainActor`, and the client's non-async closures are annotated `@MainActor in`. This was a compile error first (`main actor-isolated static property 'isSupported' can not be referenced from a nonisolated context`), not a design preference.

---

## ADR-018 — `--deep` is not used, and the DMG is notarized separately

**Decision.** `codesign` is invoked without `--deep`. The `.app` is signed, notarized, and stapled; the DMG is then built from the stapled app and receives its **own** signature, notarization, and staple.

**Why.** Two defects were found in the original pipeline before it could ever run:

1. `--deep` is deprecated by Apple and can sign nested code with the wrong identity. This bundle contains nothing nested (no frameworks, helpers, or XPC services), so it was both unnecessary and actively risky.
2. The DMG was never signed or notarized at all. Users download the disk image, and Gatekeeper assesses **it** on first open — notarizing only the `.app` inside is insufficient, and a downloaded DMG from an unnotarized image still triggers a warning.

**Also added.** A `preflight` target and `check-identity` guard, both failing in seconds rather than after a ~400-second build. Ordering `sign: check-identity bundle` matters: the original `bundle check-identity` ordering meant a missing certificate was only discovered after a full build.

**Verified without a certificate** (identity and notary profiles are absent on this machine):

| Step | Result |
| --- | --- |
| `make sign` with no identity | fails fast, lists `0 valid identities found` |
| `make sign` with a bogus identity | fails fast, "identity not found in keychain" |
| `make sign-adhoc` | `valid on disk`, `satisfies its Designated Requirement` |
| DMG assembly | mounts, contains app + `/Applications` symlink, signature survives copy |
| `codesign --verify` inside mounted DMG | passes |

**Unverified, and why.** Signing with a real Developer ID, notarization submission, stapling, and `spctl` acceptance all require Apple's servers and a paid membership. Recording them as unverified rather than claiming they work.

---

## ADR-019 — Capabilities expose pure logic functions; the root composes those

**Decision.** Each capability has both a reducer (`Needs`, `Feeding`, `Rest`, `Identity`, `Play`) and a pure function (`NeedsLogic.apply`, `FeedingLogic.apply`, …). The root `AppReducer` composes the **functions** in one pass. No reducer invokes another.

**Why the earlier design was wrong.** ADR-016 said capabilities compose with `CombineReducers`. That works for `TestStore` — `CombineReducers { Rest(); Needs() }` is used in `NicholsRestTests` — but it cannot drive the live app, because `AppModel` needs to apply an action and then read the resulting state synchronously. The workaround was calling `store.send` … except that requires a store, and the model was calling `reducer.reduce(into:action:)` directly. TCA flags that:

```
'reduce(into:action:)' is deprecated: Don't invoke a reducer directly.
Reducers are processed by the store… Or, if you don't want to send a new action
through the store, extract helpers that can be invoked by either reducer.
```

The second sentence is the design we adopted. It is TCA's own prescribed remedy, not an invention.

**Consequences.**

- `AppModel` now holds a real `StoreOf<AppReducer>` and mutates only via `send`. The deprecation is gone.
- Reducers remain the unit of exhaustive `TestStore` testing.
- Logic functions are the unit of live composition and are trivially unit-testable themselves.
- Adding a capability means writing `XLogic` + an `X` reducer + one line in `AppReducer.apply`. No reducer calls another, and no ordering hazard beyond shared fields (currently only `happiness`, where addition commutes).

**Why `State` is a wrapper, not `PetState`.** `Store.state` requires `State: ObservableState`, which needs TCA's `@ObservableState` macro. Applying that macro to `PetState` would drag TCA into `NicholsKernel`, breaking its zero-dependency rule. Instead `AppReducer.State` wraps the pet in one field, and the kernel stays clean.

---

## ADR-020 — String Catalog is compiled by the Makefile, not SwiftPM

**Decision.** The source of truth is `Packaging/Localizable.xcstrings`. `make l10n` compiles it with `xcrun xcstringstool compile` into `en.lproj/` and `id.lproj/`, and `make bundle` copies those into `Contents/Resources`. `L(_:)` in `NicholsKernel` resolves against `Bundle.main`.

**Why not SwiftPM resources.** Three findings from a spike, each of which ruled out the obvious approach:

1. **SwiftPM copies `.xcstrings` verbatim.** It does not compile it. The resource bundle contained `Localizable.xcstrings` and no `.strings` files, so `NSLocalizedString` would resolve nothing at runtime.
2. **SwiftPM puts resources in a sibling bundle.** `Bundle.main` pointed at `.build/debug` (later the assembled `.app`), and `localizations` was empty — the strings lived in `L10nSpike_L10nSpike.bundle`, which is not `Bundle.main` for an app assembled by a Makefile.
3. **`.lproj` folders in `Contents/Resources` do work.** Verified by assembling a real `.app`: `localizations` reported `["en", "id"]` and `action.feed` resolved to `Feed` in English and `Beri Makan` in Indonesian.

So the compile step belongs to the packaging pipeline, which is already the thing that assembles the bundle.

**Verified.** `xcstringstool compile` emits both `.lproj` folders; `plutil -lint` passes on each; both resolve from the shipped `.app`; the app launches with `AppleLanguages = (id)` set and does not crash.

**Why `LocKey` constants instead of raw strings.** A typo in a key is a compile error rather than a string that silently falls back to English. `CatalogTests` then verifies every `LocKey` exists in both languages, that format specifiers match between languages, and that no key is half-translated.

**Verified that the guard works.** Deleting the Indonesian value for `action.feed` made `testEveryLocKeyExistsInBothLanguages` fail with `Missing id translation for action.feed`; restoring it passed. The test is not vacuous.

**Limitation, stated honestly.** AppKit cannot change a running process's language. The settings control therefore writes `AppleLanguages` and the help text says it takes effect after restart, rather than pretending a live switch works.

---

## ADR-021 — Three AI modes, and the free tier is a server-side proxy

**Decision.** The AI settings offer exactly three choices — **On-device**, **Ultimate Bar Cloud** (free), **Your own key** — replacing the previous provider picker as the primary UI. The free tier is served by a Cloudflare Worker that holds the upstream key (`proxy/src/index.ts`, `docs/PROMO_PROXY.md`).

**Why restructure rather than add an entry.** The previous picker exposed OpenAI/Groq/OpenRouter/Ollama/LM Studio to someone who just wants their pet to talk. The three modes state a *user intent* ("free, offline, nothing leaves my Mac" / "free, no setup" / "I have my own key") and hide provider details behind Advanced, which appears only for the own-key mode.

**Why the proxy, restated.** ADR-005 established that a key in the binary is extractable. Nothing has changed except that this is now built rather than deferred.

**Constraint honoured by the UI.** `Brand.cloudProxyURL` is `nil` until a Worker is deployed. When it is nil the cloud row is shown disabled with an explanation, never offered as a working option. This matters because an option that fails on tap is worse than an option that explains itself.

**Abuse model, stated plainly.** Anonymous device id (random UUID, not hardware-derived) plus a per-IP daily cap. A user can reset their device id from Settings; the IP cap is what actually bounds abuse. Accounts would fix this and were rejected because they break the "just pick an option" flow. Recorded as a real tradeoff, not a solved problem.

**Verified.**

| Check | Result |
| --- | --- |
| Proxy unit tests (Node built-in runner, zero deps) | 21 passing |
| Quota blocks | at exactly request 40 with `retry-after` |
| Key never in a response | asserted in tests |
| Upstream error bodies not forwarded | asserted in tests |
| Client request shape against the real server | `200`, `remaining.device: 39` |
| App-side mode/device/cloud tests | 14 passing |
| Full app suite | 72 passing, 0 warnings |

**Not verified.** No Cloudflare account is configured on this machine, so deployment, KV binding, and production latency are untested. `wrangler` is not installed; the handler runs under plain Node via `proxy/dev-server.ts`, which is the same code path the Worker uses.

---

## ADR-022 — Reasoning models require a large token budget; provider errors must be filtered

**Context.** Connecting the proxy to a custom router (9Router, `eridian` combo) exposed two defects that no amount of local testing with a synthetic stub would have found. Both were discovered only by making real requests.

**Decision 1 — send `max_tokens: 1000`, not 120.** Routing combos can select a reasoning model, which spends the token budget on hidden reasoning before emitting any `content`. With a 120-token cap the response was HTTP 200, valid JSON, `content: null`, `finish_reason: "length"`. Measured on the live endpoint: 120 tokens failed intermittently, 1000 tokens succeeded 10/10. The *reply* remains short because the persona prompt caps it, not the token budget.

**Decision 2 — reject provider error text that arrives in a 200 body.** The app displayed `[CommandCode error: {…}]` and an Antigravity "no longer supported" notice as if the pet had said them. An upstream returned HTTP 200 with provider error text in `content`. `looksLikeUpstreamError()` now detects bracket-prefixed error text and known provider messages, fails the attempt, and retries once. A false-positive test ensures a legitimate line like `[happy] *stretches* hello!` still passes.

**Also added.** A single retry when a reply comes back empty or tainted, which converts most transient combo failures into successes.

**Measured after both fixes** (10 live requests through the full proxy):

| Outcome | Count |
| --- | --- |
| 200 with a real reply | 7 |
| 502 upstream-error-as-content | 1 |
| 504 timeout | 2 |
| provider errors leaked to the user | **0** |

**Honest assessment.** ~30% failure after retry is high for a shipping product, and a 60s timeout is far too long for a pet. Recommended follow-ups, in order: pin a single model instead of a routing combo, and drop the upstream timeout to ~20s so the client falls back to a scripted line quickly.

**Correction to an earlier claim in this session.** I initially reported that `eridian` was broken and returned non-streaming 504s. That was wrong: the model works, and my first failure was a 120s curl timeout against a slow reasoning path plus the too-small token budget. The real defect was configuration, not the provider. Recorded because the earlier statement was made with more confidence than the evidence supported.

---

## ADR-023 — `BrainKind.cloud` must be an enum case, not a static property

**Defect.** `BrainKind.cloud` was declared as `static let cloud = BrainKind(rawValue: "cloud") ?? .scripted`. That is *shorthand getter syntax*, not an enum case declaration. It compiles, but `BrainKind(rawValue: "cloud")` is `nil` because no such case exists, so the expression evaluates to `.scripted`. Every `CloudBrain` therefore reported `kind == .scripted`.

**Why it mattered.** The reply path worked, so nothing looked broken from the outside. But the settings UI showed "Scripted mode" while cloud replies were being served, and any future logic branching on `.cloud` would have silently taken the scripted path. It was caught only by an end-to-end check that printed both the resolved brain kind and the actual reply — the two disagreed.

**Fix.** `cloud` is a real `case` in the enum. Added `BrainKindTests`, which asserts the case round-trips through `rawValue` and that every brain reports its own kind. The specific broken construct would now fail those tests.

**Lesson recorded.** Passing tests on the data path do not prove the *observability* path. The unit tests all passed while the reported kind was wrong. The live run is what exposed it.

---

## ADR-024 — Cloudflare agent setup installed for Command Code

The official setup instructions at `https://developers.cloudflare.com/agent-setup/prompt.md` cover Claude Code, Droid, Codex, Pi, OpenCode, Cursor, Devin, Copilot, and Vibe. None match this environment, so the "other agents" section applied, adapted to Command Code's actual conventions (read from the bundled `command-code-knowledge` reference rather than guessed):

| Item | Installed as |
| --- | --- |
| Skills | `npx -y skills add cloudflare/skills --skill '*' --yes --global` → `~/.agents/skills/*`, symlinked into Command Code |
| MCP | `cmd mcp add --transport http --scope user cloudflare https://mcp.cloudflare.com/mcp` |

`npx skills` detected Command Code as a first-class target and symlinked itself, so no manual wiring was needed. OAuth completed during `mcp add`; `cmd mcp auth --status cloudflare` reports a valid token with Workers scopes (`workers-scripts.write`, `workers-kv-storage.write`, `workers-observability.read`).

The optional `cf` CLI was **not** installed: the page says to ask first, and `wrangler` already covers this project.

**Verification of the published instructions.** Fetched over HTTPS, 5,644 bytes, served as `text/markdown`, and self-declaring its canonical URL. Its commands were checked against this machine before running (`claude`, `codex`, `cursor`, `droid`, `pi`, `opencode` are all absent), which is why the "other agents" path was taken rather than a literal copy of the first block.

---

## ADR-025 — `DFRGetStatus()` is a bitmask, not a boolean

**Defect, found only by running the shipped app.** `TouchBarDetector.hasTouchBar()` tested `DFRGetStatus() == 1`. The function returns a bitmask: the same machine reported `1` at one point and `5` (`0b101`) later. With `== 1`, a genuine Touch Bar read as absent, so the app took the "no Touch Bar" branch and never started the pet. Device ids were never minted, cloud calls never happened, and `Control Strip presence activated` never appeared in the log.

**Why every test passed anyway.** All 75 tests were green while this was broken. The bug lived in the boundary between the app and a private C API, and nothing exercised that seam with a realistic value. `TouchBarClientTests` injected availability rather than measuring it, so it could not see the defect.

**Fix.** Test bit 0 of the bitmask instead of comparing to a constant:

```swift
return (status & TouchBarDetector.presentBit) != 0
```

`DFRStatusParsingTests` now pins the rule against every observed value: `1`, `5`, `7`, `9` present; `0`, `2`, `4`, `6` absent. The `5` case is the exact one that previously failed.

**How it was found.** The path was: shipped app produced no device id → instrumented `applicationDidFinishLaunching` → log said `touchBar available=false strategy=control strip (persistent)` → the two contradicted each other → probing `DFRGetStatus()` directly returned `5`.

**Lesson.** A test that injects a value cannot validate the code that *reads* that value. Boundary adapters need at least one test against real-world inputs, or the assumption inside them goes unchecked.

**Second defect, same call.** After fixing the bit test, `DFRGetStatus()` began returning `0` consistently — because the Touch Bar display powers down with the Mac display. The detector then reported "no Touch Bar" again and the app refused to launch. A one-shot hardware read must not be able to make the app unlaunchable, so presence now falls back to the `hw.model` identifier (whitelist of Touch Bar MacBook Pro models) whenever the DFR symbols exist but the status is zero.

**Verified both directions.** With the display asleep and `DFRGetStatus() = 0`, the shipped app launches and mints its device id via the model fallback (previously it exited to the "needs a Touch Bar" screen). `TouchBarPresenceFallbackTests` pins the rule: status 0 on a known Touch Bar model counts as present; status 0 on any other model does not; a missing DFR stack means no Touch Bar regardless of model.

---

## ADR-026 — The animation timeline is gated on visibility, because SwiftUI's per-frame pass dominates cost

**Measurement.** PRD §13 budgets 3% CPU. A running `TimelineView` cost **7.6%** on `MacBookPro17,1`, failing the budget. Two experiments located the cost:

| Experiment | Result |
| --- | --- |
| Lower the frame rate 15 → 8 fps | 7.6% → 7.3% (barely moved) |
| Benchmark one `PetCanvas` draw | **0.06 ms** = 0.1% of a core at 15 fps |
| Remove `TimelineView`, keep the drawing | **0.00%** |
| Hide the app (still animating) | 8–9% (unchanged) |

So the expense is not the artwork and not the cadence — it is SwiftUI's per-frame view-graph pass, which runs for any animated content. Frame rate was therefore the wrong lever.

**Decision.** `AnimatedPet.shouldAnimate` pauses the timeline when the pet cannot be seen: app inactive, display asleep, or reduce-motion on. Frame rate also reduced to 10 fps, since the documented motion (breathing over 2.5 s, blink every 6.5 s) looks identical at that rate.

**Result.** Idle CPU **0.00%**; PASS against the 3% budget. Memory stable at 73–80 MB across all runs.

**Accepted limitation.** While the app is frontmost with animation running, CPU is 8–9%. Improving that needs a `CADisplayLink`-driven `CALayer` instead of a SwiftUI timeline, which is a larger change than the budget justified. It is tolerable because this is a menu-bar agent: it is rarely frontmost, and the pet is visible while the app is in the background.

**Not done.** The full 8-hour soak. `Tools/soak.sh` supports it and short windows show no growth, but no long run is recorded.

---

## ADR-027 — Documentation is verified against code, not assumed

Five stale claims were found in the docs after the features they described had changed or had never existed. Each was corrected:

| Document | Claim | Reality |
| --- | --- | --- |
| `README.md` | "the widget seam exists" | No `TouchBarWidget` or registry anywhere in `Sources/` |
| `PROMO_PROXY.md` | "Not deployed or load-tested" | Deployed and live |
| `ROUTER.md` | Recommends lowering the timeout to 20 s | Already done (15 s attempt / 25 s total) |
| `Architecture.md` §13 | 9 make targets | 15 exist; `make l10n` — required for localization — was missing entirely |
| `PRD.md` §12 | Proxy is future work (1.3) | Shipped in v0.0.1 |

**Decision.** `Architecture.md` §14 now opens by stating the multi-widget seam **does not exist**, and describes the capability seam that does. `PRD.md` gained §16 (delivered vs specified) and §17 (soak measurements) so status is asserted from evidence rather than intent.

**Why.** Docs that overclaim caused three of the earlier problems in this project: a promised String Catalog that did not exist, a promised widget seam that did not exist, and a promised launch-at-login that did not exist. Reviewers trusted the docs over the code and were misled.

**Ongoing rule.** When a doc statement is verified as wrong, it is corrected in the same change that discovers it, and the correction is recorded here rather than silently edited.

---

## ADR-028 — Control Strip items must fit the strip, and pixel art suits a 30 pt bar

### Defect: the pet was visible but ignored every touch

**Symptom.** The pet appeared on the Touch Bar for two days and never responded to a tap, a double-tap, or any action button. All four stats sat at 0.

**Cause, from AppKit's own log:**

```
Item <private> is attached but is too large to fit without clipping. minWidth=1085.000000
```

The item was created 1085 pt wide — the full bar. The **Control Strip is only the rightmost region** (~217 pt). An oversized item is still *attached* (so it is painted, and the pet is visible) but *clipped*, and clipped content receives no touches. The pet was visible and untouchable at the same time.

**Fix.** `BarLayout` distinguishes the two contexts:

| Layout | Width | Bubble | Actions |
| --- | --- | --- | --- |
| `.compact` (Control Strip) | 217 pt | none | 1, cycling to what's needed |
| `.full` (app owns the bar) | 1085 pt | yes | all 5 |

`BarLayoutTests` pins the compact ceiling at 220 pt, so this cannot silently regress. Verified on hardware: the `too large to fit` warning is now absent and `Control Strip presence activated` still appears.

**Lesson.** "It's on screen" is not "it works". Nothing in the test suite covered item sizing against the region it occupies, and the failure mode is invisible from a distance — the pet looks fine.

### Decision: pixel art instead of vector paths

The user did not like the vector pets and asked for 2D pixel art. Measured before committing: at 30 pt tall and 2x, a **20-row grid gives exactly 3 device pixels per cell** — the only grid size that lands on integer pixels. Every sprite is therefore exactly 20×20 characters, one character per cell, in `PixelArt.swift`.

Consequences that made this worth doing:

- A sprite is reviewable as text in a diff, not buried in drawing code.
- New species cost one 20-line string array. Three were added this way (bear, monkey, rat).
- Motion is **quantised to whole cells** (`hopCells`, `swayCells`), so the grid never blurs — the usual failure when scaling drawn shapes.

`PixelArtTests` asserts every row is exactly 20 cells, every character has a palette role, and **nothing touches the left or right edge**. That last check caught two real defects during authoring: the dog's floppy ears and the rat's tail both ran off the grid.

### Idle liveliness

The pet was too static. Added a one-cell bob on each breath and a sideways fidget twice a minute, both derived from the clock so they need no state. Frame cost is unchanged (still gated by `AnimatedPet.shouldAnimate`, ADR-026).

---

## ADR-030 — Touch Bar input requires an `NSButton` from the class factory

**The bug.** The pet was visible on the Touch Bar for days and ignored every tap. Fixing the item width (ADR-028) did not help. Two further days of investigation produced this table, measured on `MacBookPro17,1` / macOS 26.2, each as the tray item's view:

| Item view | Taps received |
| --- | --- |
| `[NSButton buttonWithTitle:target:action:]`, then assign `target`/`action` | **158** |
| `[[NSButton alloc] initWithFrame:]` with overridden `mouseDown` | 0 |
| Raw `NSView` with a layer | 0 |
| `NSHostingView` | 0 |
| `NSButton` subclass overriding `hitTest:` | 0 |

The private API was never broken and the item was always added correctly (`addSystemTrayItem` returned true every time). **Only a plain, factory-created `NSButton` with a target/action receives Touch Bar input.** Subclassing it — even to add `acceptsFirstMouse` — breaks it.

**Fix.** `Sources/NicholsTray` (an ObjC target, because SwiftPM cannot mix languages) builds the item's view as:

```objc
NSButton *button = [NSButton buttonWithTitle:@"" target:nil action:nil];
button.target = target;
button.action = @selector(clicked:);
[button addSubview:swiftUIView];   // display only
item.view = button;
```

The SwiftUI content is added as a subview and never handles input; the button owns it, and its action calls back into Swift with the tap.

**Verified end to end.** 208 real taps recorded in the app, and happiness went from **0 to 100** as a result. The pet now feeds, cleans, and wakes from the bar.

**Why this took so long, and what I'd do differently.** I tested hypotheses in the wrong order: sizing, signing, Swift-vs-ObjC, retention, hit-testing, competing registration — all while the deciding variable was *how the button was constructed*. The experiment that finally worked was a minimal standalone harness, compiled from the app's own shim source, with a working reference beside it. Building that harness first would have found this in an hour. Recorded so the next private-API issue starts there.

**Also learned.** Multiple apps registering tray items interfere with each other; the strip kept stale items from earlier test builds and had to be cleared by killing every test process before a measurement was trustworthy.

---

## ADR-031 — Full-body pixel sprites at a 30-row grid, and the cropping bug

**Cropping.** `PetCanvas` had a hardcoded `.frame(width: 200, height: 30)`. The compact bar gives the pet a 120 pt slot, so a 200 pt canvas was clipped *and* left-aligned inside it. That is why the pet looked cropped on the left rather than merely small. The fixed frame is gone; the parent sizes the view and it centres with `alignment: .center`.

**Sprite geometry.** The bar is 30 pt tall at 2x. A **30-row grid with 1 pt cells gives exactly 2 device pixels per cell** — the only configuration that both fills the bar's height and keeps every cell on an integer pixel boundary. Sprites are 36 × 30 characters.

**Why full-body.** The previous 20 × 20 head-only sprites could not show legs or a tail. 36 × 30 allows head, body, front legs, and a tail within the same 30 pt height, at 3× the cell count.

**Why hard pixels.** The renderer previously drew through an anti-aliased canvas, which smoothed cell edges into grey fringes. It now:
- disables antialiasing and interpolation on the drawing context,
- aligns every cell to the device-pixel grid,
- insets each fill by -0.25 pt so adjacent cells overlap and leave no seam.

Result: hard-edged blocks with no smoothing, which is what "really pixel, not smooth pixel" asked for.

**Authoring.** The sprites are generated by a script using filled rounded rectangles and clipped triangular ears, then emitted as 36×30 string arrays. Hand-typing 30 rows of 36 characters per species produced ragged grids and stray marks; generating them removes that class of error. `PixelArtTests` still enforces width, height, palette coverage, and that nothing touches the left or right edge — that last check caught two off-grid sprites in the earlier head-only set.

**Verified.** Six distinct full-body silhouettes at true bar scale (cat, dog, capybara, bear, monkey, rat). 104 tests pass, 0 warnings.

---

## ADR-032 — The pet belongs in the system modal bar, not the Control Strip

**The problem, as reported.** The pet appeared squeezed into the right-hand strip alongside brightness, sound, and Siri, with its left side cut off. The wide left region of the bar — where the brightness slider expands to when you tap the brightness icon — stayed empty, and tapping the pet there did nothing because there was nothing there.

**Why.** A Control Strip (tray) item is confined to that narrow right-hand region, roughly 217 pt, shared with the system controls. There is no room for a pet with a body, legs, and tail, and the region's own contents crowd it. The wide left region can only be drawn by the **system modal Touch Bar**.

**Verified before changing the design** with a standalone ObjC probe:

```
+[NSTouchBar presentSystemModalTouchBar:systemTrayItemIdentifier:]   -> presents
+[NSTouchBar presentSystemModalFunctionBar:...]                      -> removed in macOS 26
```

The modal bar appeared in the main region and its button received taps, confirming the approach before any app code changed.

**New structure.**

| Surface | Role |
| --- | --- |
| System modal Touch Bar (wide, left) | The pet, its bubble, and five action buttons — the full `BarLayout.full` layout |
| Control Strip (narrow, right) | A single 🐾 button that re-presents the modal bar |

Tapping the paw re-presents the bar, which covers the case where another app's modal bar (for example the brightness slider) has taken the region.

**Tap routing.** The modal bar is wide, so a tap is routed by x-position against the same geometry `PetBarView` draws: pet zone on the left, then the five 52 pt action buttons with 4 pt gaps and a 6 pt inset. The bubble area between them is inert. Compact bars keep the single-action behaviour.

**Tradeoff, stated plainly.** A system modal bar is displaced when another app presents its own, so the pet is not always visible the way a tray item is. The paw entry point is the recovery path. This is the cost of having room for a full-body pet in the wide region, and it is the arrangement the user asked for.

---

## ADR-033 — Touch Bar taps carry no coordinates, so interactions are buttons

**Measured.** A tap on a Touch Bar button delivers an `NSTouchBarEvent` (type 37) with `locationInWindow == {0, 0}` and `window == nil`. A child `NSView` inside the button never receives `mouseDown` at all. Verified twice, on a plain button and on a button with a child view.

**Consequence.** The interactions the user asked for — "click or drag the pet", "click empty space to drop food there", "click the poop to clean it" — cannot be driven by where the finger lands. There is no tap position, and dragging is not delivered.

**Decision.** Every interaction is a **discrete button**, and the bar's button row changes to match the scene:

| Button | Does |
| --- | --- |
| pet | pet reacts, happiness up |
| feed | puts food down at a random spot; the pet then walks to it |
| eat | appears only while the pet is standing on food |
| clean | appears only when there is poop, and removes it |
| play / sleep / talk | as before |

**The walking still happens.** `PlaySession` (kernel) holds the pet's position, the dropped food, and its target; `advanceScene` steps it every 120 ms so the pet visibly walks across the bar and then eats. The pet also flips horizontal direction when walking left. So the *feel* of "drop food, pet walks over and eats" is preserved — it is just triggered by a button rather than by tapping a location.

**Rendering.** `SceneView` draws the pet at its current position, food pellets, and up to three poop glyphs, all as pixel grids matching the sprite style.

**Rejected.** Faking positions by deriving x from the event queue (the queue also reports `{0,0}`), and subclassing the button to capture `mouseDown` (subclasses receive no taps at all — ADR-030).

**Tested.** `PlaySessionTests` covers drop, clamping, walking to arrival, eating, nearest-food targeting, and settling. One real bug was found this way: `settle()` targeted `food.first`, sending the pet back to a distant item it had already passed, rather than the nearest.

---

## ADR-034 — Three Touch Bar crashes, and what each one taught

Building the interactive bar produced three hard crashes. All were AppKit assertions, and all were caused by my own code rather than the private API. Recording the exact messages because each cost real time.

**1. `NSTouchBarItemTree.m:830` — "Duplicate item identifier"**

```
Duplicate item identifier (…pet.strip.pet) found in touch bar
```

`refreshActions` appended action identifiers to a list that already began with the pet identifier, and repeated refreshes added duplicates. AppKit asserts rather than tolerating it. Fix: deduplicate with a seen-set before assigning `defaultItemIdentifiers`.

**2. `principalItemIdentifier` must be in `defaultItemIdentifiers`**

Setting it to the Control Strip anchor id — which is deliberately not a bar item — asserts. The working probe set no principal item at all, so the property is now omitted entirely.

**3. Auto Layout inside the Touch Bar's layout pass throws**

`EXC_BREAKPOINT` inside `-[NSTouchBarView layoutSubtreeWithOldSize:]`. Activating `NSLayoutConstraint`s for the item's view during AppKit's own layout pass crashes. Fix: explicit `frame` plus `autoresizingMask`, which is what the reference implementation used.

**Also:** mutating or re-presenting the bar from inside a button action trips `_NSTouchBarItemTreeBuilder` because the item tree is being walked at that moment. Bar rebuilds are now dispatched to the next runloop turn.

**Process note.** I fixed these one at a time by reading each crash report, but I should have read the *assertion reason* first rather than the stack trace — the reason names the duplicate identifier outright, and I spent two attempts on unrelated theories (principal item, constraints) before checking it. The crash log's `reason:` field is the fastest signal available.

---

## ADR-035 — Correcting ADR-033: the Touch Bar does deliver coordinates and drags

**ADR-033 was wrong**, and two working open-source projects proved it:

- `jangoeksu/TouchBarPET`
- `hamzabdr36/TouchBarPet`

Both put a **custom `NSView`** in the bar with:

```swift
allowedTouchTypes = [.direct]
wantsRestingTouches = false
override func touchesBegan(with:)  // event.touches(matching: .began, in: self)
override func touchesMoved(with:)
override func touchesEnded(with:)
```

That yields `touch.location(in:)` — real coordinates — and drag. My earlier conclusion ("taps carry no coordinates, drags are impossible") held only for `NSButton` items. The mistake was generalising from one view type to the whole API.

**Three other things I had wrong, all corrected from the references:**

| Was | Should be |
| --- | --- |
| `principalItemIdentifier` = tray anchor → `NSTouchBarItemTree` assertion | = the **canvas item**, and that id must also be in `defaultItemIdentifiers` |
| `presentSystemModalTouchBar:systemTrayItemIdentifier:` (no placement) → bar vanished | `presentSystemModalTouchBar:placement:systemTrayItemIdentifier:` with placement `1`, which stays until dismissed |
| "Auto Layout crashes the bar" | Auto Layout is fine; the crash came from activating constraints during AppKit's item-tree walk |

**Interaction now:** tap the pet (jump + happiness), tap empty space (food lands there, pet walks over and eats), drag the pet (it follows, release counts as play with a hop), tap the poop at the right end (cleans it).

**The takeover problem, and why it is inherent.** A system-modal bar **replaces** the entire Touch Bar, so brightness, sound, and Siri are unavailable while it is shown. Even the reference implementation treats this as opt-in for that reason — its default is an on-screen preview, with the hardware bar behind an explicit menu action and a "Restore normal Touch Bar" item.

So the pet bar is now behind a persisted `TouchBarPetPreference`, default **off**, with an app-menu toggle ("Show pet on Touch Bar"). Off leaves the system bar exactly as macOS had it.

**Rendering fixes from the same round:** the food was a 5-cell cross, which read as a plus symbol; it is now a drumstick (meat block plus bone). The poop gained a tapered top tier so it reads as a silhouette rather than a rectangle. Reactions add a whole-cell hop (`reactionHop`) that decays over ~0.5s, so a tap visibly jumps instead of only changing pose.

---

## ADR-036 — Poop hit-testing, reachable controls, and food variety

**Poop taps did nothing.** Two compounding bugs:

1. The hit test used a fixed threshold (`x > 0.82`) while the renderer places glyphs at computed positions derived from the bar width and glyph size. Taps landed where nothing was drawn, and taps *near the pet* were claimed as poop.
2. Because the pet sits mid-bar and the poop region was a whole band, a tap on the poop could also be interpreted as petting.

Fixed by exposing the renderer's own positions (`PlaySession.poopPositions`) and hit-testing those exact spots with a tight tolerance (0.022 of the bar). Clean is now positionally accurate, which is what "remove the Clean button, tap the poop instead" requires.

**The Touch Bar toggle was unreachable.** An `LSUIElement` app has no visible menu bar unless it is frontmost, so an app-menu checkbox was effectively invisible. The toggle now lives in the **menu bar popover** (a touchbar glyph button that shows its state), with the app-menu item kept as a secondary route.

**Buttons removed.** The canvas is one full-width view, so the old action row was never rendered — and the remaining button plumbing was dead code. With direct interaction available, Feed and Play are gone: tap empty space to drop food, tap or drag the pet to play. Sleep became unreachable in the process, so **tapping the pet while it is asleep wakes it**, and the popover retains the sleep action.

**Food variety.** A single drumstick got repetitive, so the glyph now draws one of four snacks — drumstick, burger, pizza slice, fried egg — chosen per food item and stable for that item's lifetime (`variant: abs(id.hashValue) % 4`). That value is hashed from the item's UUID, so shape cannot flicker mid-walk.

**Reaction.** Taps, drag-release and wake all set `reactionHop`, which lifts the sprite by whole cells and decays over ~0.5 s. The hop is quantised to cells so the pixel grid never blurs.

---

## ADR-037 — The menu bar icon was blank, and the canvas was the wrong view

Two bugs reported as three symptoms.

**The menu bar item existed but was invisible.** `NSStatusItem` was created (confirmed as `NSSceneStatusItem` in the log), but the icon was drawn by hand inside `lockFocus`. That path silently produced an empty image, so the item occupied no visible width and could not be clicked — hence "no popover". Replaced with an SF Symbol (`pawprint.fill`) with a text fallback, which cannot render blank.

**The canvas hosted the wrong view.** `PetCanvasView` wrapped `PetBarView`, which draws the pet in a 200 pt zone plus a five-button action row. Two consequences, reported as separate problems:

- The Feed/Play buttons were real and still visible, even after the action plumbing was removed.
- `SceneView` was confined to the 200 pt zone, so poop glyphs were drawn at fractions of 200 pt while the hit test used fractions of the full 1085 pt bar. Taps could never land on a glyph.

Replaced with `CanvasSceneView`: the scene at full width, the speech bubble, and no buttons.

**Also:** the bar takeover persisted because an earlier test run wrote `touchbar.petEnabled = true` into the real user defaults, where it survived every subsequent launch. The preference was deleted and the default is **off**, so the app no longer claims the bar unless the user opts in.

**Lesson.** A UI element that exists in the hierarchy is not the same as one that is visible and clickable. Checking that the status item was *created* hid the fact that it had no pixels.

---

## ADR-038 — A missing SF Symbol, and a nil dependency behind an early return

**The popover toggle was invisible.** I used `Image(systemName: "touchbar.fill")`. That symbol **does not exist** in SF Symbols, so the button rendered as a zero-width, unclickable control — present in the view tree, absent on screen. Verified by asking AppKit directly:

```
touchbar              -> MISSING
touchbar.fill         -> MISSING
rectangle.bottomthird.inset.filled -> exists
```

Replaced with a text pill ("On bar" / "Off bar"), which cannot render empty.

**Enabling the pet did nothing.** `presence` (the Touch Bar strategy object) was constructed inside `start()`, *after* the early return added for the opt-in preference. With the preference off, `start()` returned before assigning it, so `presence` stayed `nil` and `setTouchBarPetEnabled(true)` called `presence?.activate(...)` on nil — silently doing nothing.

Fixed by constructing `presence` unconditionally and only *activating* it when opted in. Construction and activation are different things; conflating them is what hid the bug.

**Repeated class of mistake, worth naming.** Both bugs are "the thing exists but does nothing visible":
- status item created, icon blank (ADR-037)
- toggle button created, symbol missing (this ADR)
- presence object expected, never constructed (this ADR)

Checking for existence is not checking for effect. The reliable check is the observable outcome: does the bar appear, does the icon show pixels, does clicking change state.

**Preference state.** Testing wrote `touchbar.petEnabled = true` into the real user defaults twice, and cfprefsd kept serving the cached value after deletion while the app was running. Deletion must happen with the app quit, then the app relaunched.

---

## ADR-039 — The tray paw toggles the bar; the scene sits on a time-of-day hillside

**Tray paw as a toggle.** The Control Strip paw fixture had become a one-way "show"
button once the popover grew a toggle. It is now a real switch, and the icon states
the current state: `pawprint.fill` when the pet bar is showing, `pawprint` when it is
hidden. This matters because the Control Strip is the only control always reachable
beside brightness and sound — using it as the switch means the bar can be dismissed
without opening the popover.

Both symbols were verified to exist before use; the previous `touchbar` symbol did
not, which is how a button ended up invisible (ADR-038).

**Background.** The scene now draws a hillside: sky gradient, two ridge silhouettes
offset from each other, a ground strip, a conifer treeline, and low bushes. Colours
come from `SkyPalette`, which interpolates through key frames across the day —
night (with stars), dawn, morning, midday, afternoon, dusk, night.

Design constraints that shaped it:

- The bar is **30 pt tall**, so a "mountain" is really a silhouette band. Two ridges
  at different heights give depth without clutter.
- Conifers need **wide crowns** at this height; the first attempt used tall thin
  triangles and they read as spikes. Crown width is now 0.92–1.15× the tree height.
- Colours interpolate continuously rather than snapping at hours, so light shifts the
  way it does outside. `SkyPaletteTests` asserts night is darker than midday, the
  `isNight` flag only holds at night, every value stays in 0–1 across all 24 hours,
  adjacent minutes cannot jump by more than 0.08, and hours wrap correctly.
- The palette refreshes on a 5-minute timer, which is far finer than it visibly
  changes and costs nothing.

**Verified visually** by rendering one strip per hour (02:00, 06:30, 09:00, 12:00,
16:00, 18:30, 21:00) and inspecting the result: stars and dark blue at night, pink
dawn, bright blue day, warm afternoon, orange dusk.

---

## ADR-040 — The tray toggle needed the watchdog to respect the preference

**Symptom.** Tapping the tray paw flipped its icon (filled ⇄ outline) but the bar
stayed on screen. The menu-bar toggle worked.

**Cause.** Two code paths owned the same decision. `toggleFromTray` set the
preference and dismissed the bar, but a 5-second watchdog (`rePresentIfNeeded`)
re-presented it whenever `bar.isVisible` was false, without consulting the
preference. So the bar came back within one timer tick, which looked like the toggle
doing nothing. The menu-bar path worked because it went through
`setTouchBarPetEnabled`, whose `deactivate()` invalidates the strategy — a different
route to the same state, which is exactly why the two disagreed.

**Fix.** The watchdog now returns early when the preference is off. One owner of the
decision, checked by every path that can present.

**Lesson.** Two paths mutating the same state will diverge. This one was invisible
in code review because each path was individually correct.

---

## ADR-041 — Sleep was unreachable after the action buttons were removed

**Symptom.** Energy stayed at 0 and the pet could not be put to sleep.

**Cause.** Sleep was only reachable from the old action-button row. When that row
was removed in favour of direct touch, tapping the pet was wired to *wake* it, and no
input was left that would put it to sleep. Since energy only recovers while asleep,
the stat was permanently pinned at 0.

**Fix.** A press held on the pet for 0.6 s toggles sleep. Quick tap still pets (or
wakes); drag still plays. `touchesEnded` also checks the duration, because the Touch
Bar does not reliably deliver `touchesMoved` while a finger is held still.

**Lesson.** Removing an input surface removes every action that lived on it. The
check is not "does this action still exist in the model" but "is there a gesture that
reaches it".

---

## ADR-042 — Sleep feedback: slower stats hid the recovery, and the pose never changed

Three separate defects behind "sleeping does nothing".

**Energy was recovering, but imperceptibly.** At 18/hour a sleeping pet gains
0.3/minute. With a 60-second heartbeat the displayed value moved once every ~3
minutes, and a full refill took 5.6 hours. Raised to 60/hour (about a point a minute,
under two hours to refill) and the heartbeat now ticks every 10 s while asleep. Both
numbers are judgement calls, recorded here so they are not mistaken for constants of
nature.

**The sleeping pet did not look asleep.** `showSleepGlyphs` was set by the pose
resolver and never read by the renderer — dead state. The renderer now:
- squashes the sprite to 0.62× vertically and sinks it to the ground line, so the
  silhouette is lying down rather than standing with closed eyes;
- uses a matching row step (`cell * lyingScaleY`). The first attempt scaled each
  cell but kept the standing row step, so rows overlapped into an unreadable mush;
- draws three "Z"s to the **right** of the pet. Above it was impossible: a 30 pt
  canvas clips anything drawn outside its bounds, which is why earlier attempts
  produced one clipped glyph or nothing at all. The marks are dark blue-grey, not
  white — white on a midday sky was invisible.

**Poop existed but could not be seen or tapped.** Three glyphs were drawn at the far
right in brown-on-brown over the treeline, and the hit test used positions derived
from the old renderer. Poop now sits on open grass at fixed anchors (0.72, 0.64,
0.56), uses the same anchors for hit-testing, and has a lighter cap plus a dark
outline so it reads against grass and trees alike.

**Tests encoded an impossible expectation.** Three suites asserted
`energy = before + 60`, which now exceeds the 0–100 clamp. The old rate simply never
saturated within an hour, so the tests never had to think about the ceiling. Updated
to `min(100, …)`, which is the behaviour the domain actually guarantees.

---

## ADR-043 — Extracting the scene rules into a tested capability

`AppModel` had grown to ~715 lines and owned the tap-resolution rules — poop
hit-testing, pet proximity, sleep-vs-pet — inside the AppKit adapter. That is exactly
the drift ADR-014 was written to prevent, and it had already produced three bugs that
a test would have caught: poop not hittable, poop competing with the pet, taps
outside the bar unclamped.

**Extracted** into `NicholsScene`, following the existing capability pattern:

- `SceneLogic.resolveTap(at:scene:poopCount:isSleeping:) -> TapIntent` — a pure
  function returning what a tap means. No mutation, no AppKit.
- `Scene` — a `@Reducer` over the shared `PetState`, composed like the others. It
  intentionally mutates nothing, because the scene lives in `PlaySession`
  (presentational) rather than in `PetState`.

**Narrow on purpose.** Only the rules moved; `AppModel` keeps the timers, the
`PlaySession` mutation and the view-facing surface. A wider refactor would have
touched working animation code for no gain. `AppModel` is still ~720 lines, which is
larger than ideal — this change removes the *untested logic*, not all the wiring.

**Result:** 124 tests (7 new), 0 warnings, no behaviour change. The priority rule
that caused the reported bug is now pinned by
`testPoopWinsOverPetWhenBothAreNear`.

---

## ADR-044 — Sleep ignores food, visible Zzz, idle wandering, leg stride

**A sleeping pet walked and ate.** `canvasTapped` had no sleep check on the
`dropFood` branch, and `advanceScene` never re-checked sleep once the loop started.
So dropping food put a pellet down, the pet walked to it, and the eat step fired
`feed` — all while asleep. Fixed in both places: `SceneLogic.resolveTap` now returns
`.ignore` for open-space taps while sleeping, and the walk loop breaks if the pet
falls asleep mid-walk. Cleaning still works while asleep, which is deliberate.

**Zzz existed but could not be seen.** It was drawn in dark blue-grey at roughly one
cell tall — present in the render, invisible on screen. Three attempts were needed
because two constraints only became obvious from looking at output:

1. A 30 pt canvas **clips** anything drawn above it, so marks above the pet vanished.
2. White on a midday sky was invisible; dark blue merged with the pet.

Current version draws three glyphs at 2.4–4.4 cells, bright blue with a dark edge
outline (two passes), to the right of the pet and inside the frame.

**Idle wandering.** With no food and no other activity, the pet picks a random spot
and walks there. Frequency is personality-driven via
`Balance.wanderInterval(personality:)` — Hyper every 12 s, Lazy every 34 s — so the
character reads differently without any extra state. It uses the same scene step
loop as food-walking, so a sleeping or eating pet is never interrupted.

**Leg stride.** The renderer offsets the bottom ~22 % of the sprite (the legs)
horizontally by ±0.35 cells, alternating per side, driven by `legPhase`. The phase
only advances while the pet is actually travelling (`swayCells != 0`), so the legs do
not wave while it stands still. At 30 pt tall this reads as a small shuffling step
rather than articulated legs — honest limitation of the size, not of the approach.

---

## ADR-045 — Sleep and walk needed to change silhouette, not just scale

**Sleep read as "sitting", not lying.** The first attempt squashed the whole sprite
uniformly to 0.62, which produces a short standing pet. Real lying-down has a
different distribution: the body flattens while the head stays readable. Now the body
rows compress to 0.46 and a further 0.75 on top of that, while the head rows keep
their height, and the whole thing sits on the ground line. The Zzz sits to the right.

**The walk looked like dragging because two things were wrong:**

1. The leg offset was **0.35 cells** — a third of a point at this scale, which is
   literally invisible. Now a whole cell, alternating per side.
2. The cycle was keyed off `swayCells`, which is the idle *fidget*, not travel. A pet
   walking to food therefore never animated at all. It is now keyed off
   `isTravelling` (scene has a `targetX`), so the legs move precisely when the pet is
   actually going somewhere.
3. Added a one-cell body lift on alternate steps. At 30 pt tall, leg offsets alone
   are too small to read; the vertical bob is what actually communicates "stepping".

**Honest limitation.** This is still a two-frame shuffle, not articulated legs. Proper
gait would need either per-species walk sprites (2–3 frames each) or a taller canvas,
and the bar is fixed at 30 pt. The current result reads as walking rather than
floating, which is the specific complaint being addressed.

---

## ADR-046 — Sleep is shown by eyelids and animated text, not by deforming the pet

**The lying-down pose was worse than the problem.** Squashing the sprite to 0.46 —
even with the head held upright — read as a *flattened* pet, not a resting one. Two
attempts at tuning the ratio both looked wrong, so the deformation is gone entirely.
The pet stays upright.

**What actually communicates sleep now:**

1. **Closed eyelids.** Previously the eye pixels were simply deleted
   (`if eyesClosed { continue }`), which left empty sockets. They are now replaced by
   a short horizontal lid across each eye. `isEyeRow` also had a bug worth noting: it
   matched any isolated ink cell, so the *nose* was being flattened into a lid too.
   It now requires at least two isolated ink cells in a row, which is how the sprites
   are authored (two eyes, or two eyes plus a nose).
2. **Animated "zzz" in real text**, beside the pet. Pixel-drawn marks failed three
   times for structural reasons: a 30 pt canvas clips anything above the sprite,
   cell-sized glyphs were a few points across, and dark-on-dark or light-on-sky had no
   contrast. Text sidesteps all of it — three rounded "z"s of increasing size drift up
   and to the right, fading as they rise, on a 1.6 s loop. `reduceMotion` renders a
   static frame.

**Lesson.** When a visual keeps needing tuning, the medium may be wrong rather than
the values. Three rounds of adjusting pixel Zzz were stuck on the canvas being 30 pt
tall; a text overlay is legible at any size and was a smaller change than the fourth
pixel attempt would have been.

---

## ADR-047 — Reducing the species set required a migration

**Removing species is not a code-only change.** `Species` used synthesised `Codable`,
so a saved pet whose species was `"dog"`, `"monkey"`, or `"rat"` would throw during
decode. `StateStore` treats any decode failure as corruption: it moves the file to a
backup and starts a fresh pet. So deleting three enum cases would have silently
destroyed the name, stats, age, and identity of any user who had chosen one of them.

This was caught by checking the live save file rather than assuming: it contained
`"rat"`, which no longer existed in the enum.

**Fix.** `Species` now decodes tolerantly: an unrecognised raw value falls back to
`.cat` instead of throwing, so the rest of the pet survives and only the species
changes. `RemovedSpeciesTests` covers `dog`, `monkey`, `rat` and a nonsense value, and
asserts the name and stats are preserved.

**Verified on the real save file.** After restarting, the stored `"rat"` became
`"cat"` with the name (`nick`) and satiety (91.7) intact.

**Shipped set:** cat, capybara, bear. The picker in Settings and onboarding is
`ForEach(Species.allCases)`, so it followed automatically — no view changes needed.
Localisation keys for the removed species were deleted from the String Catalog, and
`CatalogTests` confirms every remaining `LocKey` still resolves in both languages.

**Lesson.** An enum is a persistence format. Deleting a case is a schema change and
needs the same care as altering a database column.
