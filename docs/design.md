# Ultimate Bar — Design

Brand is a build variable. Code name `nichols`. Everything below assumes display name **Ultimate Bar**.

---

## 1. Design principle

**The Touch Bar is a 1085 × 30 pt canvas, not a screen.** It is glanceable, non-keyboard, touch-only, and 30 points tall. Every decision follows from that:

1. **One idea per glance.** Never two competing focuses.
2. **Touch-first.** Every target ≥ 40 × 30 pt. Nothing depends on hover, right-click, or modifiers.
3. **Legible dark.** The bar sits on OLED-adjacent hardware; treat the background as near-black and never rely on thin 1 px strokes.
4. **The pet is the anchor.** Other content orbits it; nothing is allowed to push it off the bar.
5. **Calm motion.** Ambient life, not attention-grabbing. Nothing flashes, bounces, or loops at high frequency.

## 2. Spatial system

| Zone | Width (pt) | Purpose |
| --- | --- | --- |
| Pet | 180 | Animated character |
| Bubble | flexible (min 240) | Speech or status, single line |
| Actions | 5 × 56 + 8 gap | Feed, Play, Clean, Sleep, Talk |

Total fixed: 180 + 288 = 468 pt; 617 pt remain flexible for the bubble. On overflow the bubble truncates first, then actions collapse to icon-only, then the pet holds and the rest hides.

```
 0        180                            ~797        1085
 ├─────────┼──────────────────────────────┼───────────┤
 │  PET    │  BUBBLE                      │ ACTIONS   │
 │  🐱     │  "I'm hungry…"               │ 🍖 ▶ 🧹 💤 💬│
 └─────────┴──────────────────────────────┴───────────┘
```

### Vertical rhythm
The bar is 30 pt. Use a 2 pt inner margin, leaving a 26 pt content box. The pet's visual height is 24 pt (fits with 1 pt optical breathing room top and bottom). Text is 13 pt semibold — the smallest size that stays readable at arm's length.

## 3. Color

Dark-only surface. No light mode; the hardware is always dark.

| Token | Value | Use |
| --- | --- | --- |
| `bar.background` | `#0A0A0C` | Item background |
| `text.primary` | `#F5F5F7` | Bubble text, labels |
| `text.secondary` | `#8E8E93` | Idle hints, disabled labels |
| `accent` | `#FFB84D` | Active/pressed action, happy state tint |
| `accent.cool` | `#5AC8FA` | Sleep state, info |
| `danger` | `#FF6B6B` | Critical stat, dirty state |
| `poop` | `#8B5E34` | Poop glyph |
| `species.cat` | `#E8A87C` body, `#3A3A3C` markings | Cat palette |
| `species.dog` | `#C6A27A` body, `#6B4E3D` ear | Dog palette |
| `species.capybara` | `#B08968` body, `#7F5539` snout | Capybara palette |

Contrast: `text.primary` on `bar.background` is ~17:1. `text.secondary` is ~5.2:1 — passes AA for the 13 pt semibold used.

Personality shifts the pet's **saturation**, not hue: Lazy −15%, Hyper +15%, Grumpy +5% with slightly desaturated eyes.

## 4. Typography

| Role | Face | Size | Weight |
| --- | --- | --- | --- |
| Bubble text | SF Pro Text | 13 | Semibold |
| Action label | SF Pro Text | 10 | Medium |
| Settings titles | SF Pro Display | system default | Semibold |
| Pet name in popover | SF Pro Display | 15 | Semibold |

The Touch Bar has no line wrapping worth using; bubble copy is authored to ≤ 60 characters and hard-truncated at the tail with `…`.

## 5. The pet

### 5.1 Construction

**Superseded by pixel art (ADR-028).** Species are 20×20 character grids in
`PixelArt.swift`, rendered with a 20-row grid so each cell is exactly 3 device
pixels at 2x. Motion is quantised to whole cells (`hopCells`, `swayCells`) so the
grid never blurs. Six species ship: cat, dog, capybara, bear, monkey, rat.

The vector approach below was the original design and is retained for reference;
it is no longer used for rendering.

Each species was built from named parametric parts so poses are interpolations of parameters, not separate drawings:

```swift
struct PetParameters {
    var bodyScale: CGFloat      // 1.0
    var bodySquash: CGFloat     // vertical squash (breathing)
    var headOffset: CGSize      // bob
    var earAngle: Double        // radians, ±
    var tailAngle: Double
    var eyeOpenness: CGFloat    // 0 closed … 1 open
    var mouthCurve: CGFloat     // −1 sad … +1 smile
    var legPhase: Double        // walk/idle shuffle
    var tilt: Double            // whole-body rotation
}
```

A `Pose` is just a `PetParameters` value; the renderer draws the species' `Path`s from those parameters. Three poses (rest, sleep, sad) plus procedural modifiers cover all states.

### 5.2 Species silhouettes

Distinct at 24 pt tall — silhouette-first, detail-second:

- **Cat** — triangular ears, tapered body, long curled tail, whisker stubs. Most angular.
- **Dog** — floppy rounded ears, broader chest, short wagging tail, rounded snout. Widest.
- **Capybara** — rectangular head, tiny ears on top, no visible tail, blocky muzzle, highest body-to-head ratio. Most horizontal.

Rule: at 24 pt, each must be identifiable from a solid black silhouette. That is the acceptance test for the vector art.

### 5.3 Poses and states

| Pose | Trigger | Visual |
| --- | --- | --- |
| Rest | default | Breathing 0.4 Hz, occasional blink every 4–9 s (random) |
| Happy | happiness > 70 | Same + closed-eye smile, tail wag 1.2 Hz |
| Hungry | satiety < 30 | Head droop, mouth flat, small "…" bubble |
| Sleepy | energy < 30 | Half-lidded eyes, slower breathing |
| Sleeping | Sleep action | Eyes closed, `Z` glyphs drifting up, body squashed 8% |
| Dirty | hygiene < 30 | Slight desaturated body, fly glyph orbiting |
| Sad | any stat ≤ 15 | Tilt −8°, drooped ears, mouth −0.8 |
| Eating | Feed action | Chew cycle 3 × at 2 Hz, then settle |
| Pooping | poop spawn | Crouch 2 frames then a `poop` glyph appears beside the pet |
| Playing | Play action | Two hops, 120 ms apart |

Reduced motion: with `NSWorkspace.shared.accessibilityDisplayShouldReduceMotion`, all loops become a static pose plus opacity crossfades only.

### 5.4 Animation timings

| Motion | Duration | Curve |
| --- | --- | --- |
| Blink | 90 ms | ease-in-out |
| Breathing cycle | 2.5 s (Lazy 3.2 s, Hyper 1.8 s) | sine |
| Tail wag cycle | 0.8 s | sine |
| Reaction bounce | 240 ms | spring, damping 0.6 |
| Pose transition | 180 ms | ease-out |
| Bubble appear | 120 ms fade + 4 pt rise | ease-out |
| Bubble hold | 3.5 s | — |
| Bubble dismiss | 160 ms fade | ease-in |

Personality tempo multiplies cycles: Lazy 1.3×, Hyper 0.7×, Grumpy 1.1×.

## 6. Interaction design

### 6.1 Touch Bar

| Gesture | Target | Response |
| --- | --- | --- |
| Tap | Pet | Bounce + line (scripted, or model if a chat is open) |
| Long-press ≥ 500 ms | Pet | Focus the popover input |
| Tap | Feed | Eating pose + bubble + satiety +25 |
| Tap | Play | Two hops + happiness +12, energy −8 (disabled < 15 energy) |
| Tap | Clean | Sweep animation, poop removed, hygiene +35 |
| Tap | Sleep | Sleep pose, energy recovers (tap again to wake) |
| Tap | Talk | Opens/focuses popover input |

Feedback latency target 16 ms; every tap gives *some* visual acknowledgement even if the underlying action is a no-op (e.g. Play when exhausted → head shake + "too tired" line).

### 6.2 Menu bar popover

Left-click the status icon:

```
┌──────────────────────────────────┐
│  🐱 Mochi            │  Settings │   ← title row
├──────────────────────────────────┤
│  Satiety   ███████░░░  72        │   ← compact stat bars
│  Energy    █████░░░░░  55        │
│  Hygiene   ████████░░  80        │
│  Happiness ██████░░░░  63        │
├──────────────────────────────────┤
│  ┌────────────────────────────┐  │
│  │ You: how are you today?    │  │   ← transcript (last ~6)
│  │ Mochi: sleepy but happy!   │  │
│  └────────────────────────────┘  │
│  ┌────────────────────┬───────┐  │
│  │ Say something…     │ Send  │  │
│  └────────────────────┴───────┘  │
└──────────────────────────────────┘
```

- Width 320 pt. Popover, not a window.
- Stat bars use the same semantic colors as the bar.
- Transcript is last 6 messages, scrollable, not persisted beyond the session by default (a setting can opt in).
- Model status is shown as a one-line footer: `On-device` / `OpenAI · gpt-4o-mini` / `Scripted mode`.

## 7. Settings

Menu: **Ultimate Bar → Settings… (⌘,)** and **Ultimate Bar → About Ultimate Bar**. Also reachable from the popover. Standard SwiftUI `Settings` scene, tabs in the toolbar, 480 × 360 minimum.

### Pet pane
- Species picker — three illustrated radio cards (silhouette + label), live preview of the pet at bar scale.
- Name — text field, 1–20 chars, validated inline.
- Personality — segmented: Lazy / Hyper / Grumpy / Custom (Custom reveals a 200-char text field with character count).
- Stats — a "Reset pet" action behind a destructive confirmation, and a "Feed/Clean from here" convenience row for testing.
- Preview strip — a live replica of the Touch Bar at 1× showing the pet, so users can see changes without looking down.

### AI pane
- **Brain** status card: current provider, availability, and a "Test" button.
- Provider — radio: `On-device (Apple Intelligence)`, `OpenAI-compatible`, `Anthropic`. Unavailable options show *why* in `text.secondary` (e.g. "Needs Apple silicon and macOS 26" / "Enable Apple Intelligence in System Settings").
- OpenAI-compatible fields — Base URL (with preset menu: OpenAI, Groq, OpenRouter, DeepSeek, Ollama, LM Studio), Model, API Key (`SecureField`, with a "stored in Keychain" footnote).
- Anthropic fields — Model, API Key.
- Privacy note — "Conversation is sent only to the endpoint above. On-device mode makes no network requests."
- Conversation language — Follow system / English / Bahasa Indonesia.

### General pane
- Launch at login (`SMAppService`).
- Reduced motion (mirrors system, allows override).
- Show scripted idle lines (on by default) — see ADR-009.
- Touch Bar presence: "Always visible" (Direct only) / "Only when Ultimate Bar is active". The first is disabled with explanation in MAS builds.
- Language override (system/en/id).

### About pane
- Brand name + version, species credit, and links: docs, privacy, report an issue.
- Codename shown small: `nichols` (helps issue triage).

## 8. Onboarding (first run)

One small window, three steps, no account, no network:

1. **Meet your companion** — species choice with a large animated preview (the pet idles and blinks).
2. **Name it** — text field pre-filled with a species-suggested name; personality segmented control beneath.
3. **Where it lives** — a short explainer that it appears on the Touch Bar, plus the brain status card (on-device / BYOK / scripted) so the user knows immediately whether it can talk.

Then a single primary button: **Let it loose** → window closes, popover opens once with a greeting line, pet appears on the bar.

Onboarding is skippable only by quitting; it is not shown again once completed (flag in state).

## 9. No-Touch-Bar screen

If no Touch Bar is present:

```
┌─────────────────────────────────────────┐
│  Ultimate Bar needs a Touch Bar         │
│                                         │
│  This Mac has no Touch Bar, so your     │
│  pet has nowhere to live. Ultimate Bar  │
│  is built for Touch Bar MacBook Pro     │
│  models (2016–2021).                    │
│                                         │
│  [ Quit ]              [ View docs ]    │
└─────────────────────────────────────────┘
```

No fallback pet. Honest, short, and exitable. The app does not register a status item in this mode.

## 10. Copy voice

- The pet speaks in short, warm, slightly playful sentences, ≤ 60 characters per bubble.
- UI chrome is terse and neutral ("Satiety", "Clean", "Send").
- No exclamation-mark spam; at most one per bubble.
- Both `en` and `id` are authored, not machine-translated. Indonesian keeps the same brevity and informal register ("Aku lapar…" not "Saya merasa lapar").

Example line pools (scripted, non-AI):

| Mood | en | id |
| --- | --- | --- |
| hungry | "My tummy is rumbling…" | "Perutku keroncongan…" |
| sleepy | "Five more minutes…" | "Lima menit lagi ya…" |
| dirty | "It smells in here." | "Bau di sini." |
| lonely | "You've been gone a while." | "Kamu lama pergi." |
| happy | "Best day ever." | "Hari terbaik." |
| critical | "Please… a little help." | "Tolong… sedikit bantuan." |

## 11. Accessibility

- Every Touch Bar item has an `accessibilityLabel` and `accessibilityRole = .button`.
- State is never encoded by color alone: dirty shows a fly glyph, critical shows a `!` badge.
- `Reduce Motion` → static poses + fades.
- Dynamic type does not apply to the bar (fixed 30 pt), so all bar text is authored to fit at 13 pt; the popover honors system text size.
- VoiceOver on the popover reads stat values as "Satiety, 72 percent".

## 12. Icons

- Menu bar: a 18 × 18 template PDF of a minimal paw-in-a-rounded-bar glyph; `isTemplate = true` so it adapts to menu bar appearance.
- App icon (Direct build, DMG): a rounded-square with the bar silhouette and one eye peeking over it — the "pet living on the bar" idea, recognizable at 16 pt.
- Action glyphs: `fork.knife` (Feed), `play.fill` (Play), `bubbles.and.sparkles` or a bespoke broom (Clean), `moon.zzz.fill` (Sleep), `bubble.left.fill` (Talk) — SF Symbols, weight .semibold, 14 pt.
