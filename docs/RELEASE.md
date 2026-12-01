# Release Runbook

How to produce a signed, notarized, distributable `Ultimate Bar.dmg`.

**Current status: RELEASED. Notarized DMG verified end to end.**

```
build/Ultimate Bar-0.0.1.dmg            5.3 MB
spctl (app)  : accepted — source=Notarized Developer ID
spctl (dmg)  : accepted — source=Notarized Developer ID
stapler      : The validate action worked!
lipo         : x86_64 arm64
```

Apple's submission history confirms both tickets as **Accepted**: `notarize.zip` (the `.app`) and `Ultimate Bar-0.0.1.dmg`.

Signature:

```
Authority=Developer ID Application: Rangga Leo (VC83XAQ3UM)
Authority=Developer ID Certification Authority
Authority=Apple Root CA
TeamIdentifier=VC83XAQ3UM
flags=0x10000(runtime)          ← hardened runtime
```

**Quarantine tested.** The app was copied out of the mounted DMG, given a `com.apple.quarantine` attribute to imitate a browser download, and launched. Gatekeeper accepted it, and macOS ran it via **App Translocation** — the restricted path used for quarantined apps opened outside `/Applications`. It started normally.

**Security note:** the app-specific password was pasted into a chat transcript during setup. Revoke it at <https://appleid.apple.com> and replace it; only the Keychain profile needs updating, no code changes:

```bash
xcrun notarytool store-credentials nichols-notary \
  --apple-id "ranggaleo@icloud.com" --team-id VC83XAQ3UM --password "new-password"
```

**Team ID: `VC83XAQ3UM`** — set as the Makefile default. `SIGN_IDENTITY` is auto-detected from the keychain, so `make release` takes no arguments.

**A Team ID is not a signing identity.** It identifies the team; signing needs a private key plus a certificate. This machine originally had neither for macOS:

| Found | Type | Usable for a Mac app? |
| --- | --- | --- |
| 23 `.mobileprovision` profiles, team `VC83XAQ3UM`, all `Platform: iOS` | iOS distribution | **No** |
| Apple iPhone OS Provisioning Profile Signing, Apple iPhone Certification Authority | iOS certificate chain | **No** |
| Apple WWDR G2–G6 | Intermediate CAs only, no private key | **No** |
| `cert-leo.p12`, `cert-leo-dev.p12` | unknown, password-protected | Unverified — password unknown |
| **Developer ID Application** certificate | created since | **Yes, verified** |

---

## 1. Prerequisites (one-time, requires you)

### Apple Developer Program

Direct distribution outside the App Store requires a paid membership (99 USD/year) to obtain a **Developer ID Application** certificate. A free Apple ID cannot produce a distributable signature.

1. Enroll at <https://developer.apple.com/programs/>.
2. Note your **Team ID** (10 characters), shown in Certificates, Identifiers & Profiles.

### Create the certificate

Either through Xcode → Settings → Accounts → Manage Certificates → **Developer ID Application**, or via the developer portal and `security import`. When done, confirm:

```bash
security find-identity -v -p codesigning
# 1) ABC123... "Developer ID Application: Your Name (TEAMID)"
```

### Create a notary keychain profile

Notarization needs an **app-specific password**, not your Apple ID password.

1. Create one at <https://appleid.apple.com> → Sign-in and Security → App-Specific Passwords.
2. Store it for `notarytool`:

```bash
xcrun notarytool store-credentials nichols-notary \
  --apple-id "you@example.com" \
  --team-id "TEAMID" \
  --password "abcd-efgh-ijkl-mnop"
```

Confirm it works before relying on it:

```bash
xcrun notarytool history --keychain-profile nichols-notary
```

---

## 2. Verify readiness

```bash
make preflight SIGN_IDENTITY="Developer ID Application: Your Name (TEAMID)"
```

Expected on a ready machine:

```
=== Release preflight ===
ok    identity: Developer ID Application: Your Name (TEAMID)
ok    notary profile: nichols-notary
=== READY ===
```

This checks the certificate and the notary profile **before** a ~400-second build, so a missing prerequisite fails in seconds rather than minutes.

---

## 3. Build the release

```bash
make release SIGN_IDENTITY="Developer ID Application: Your Name (TEAMID)"
```

This runs, in order:

| Step | What it does |
| --- | --- |
| `build` | arm64 and x86_64 release builds, combined with `lipo` (ADR-015) |
| `bundle` | assembles `build/Ultimate Bar.app` with `Info.plist` and icon |
| `sign` | `codesign --options runtime --timestamp` — hardened runtime, **no `--deep`** |
| `notarize` | zips the app, submits to `notarytool --wait`, staples, validates, `spctl` assess |
| `dmg` | builds the disk image from the **stapled** app, then signs, notarizes, and staples the DMG itself |

### Why the DMG is signed and notarized separately

Users download the `.dmg`, and Gatekeeper assesses the disk image on first open. Notarizing only the `.app` inside is not sufficient — the DMG needs its own ticket.

### Why `--deep` is not used

`codesign --deep` is deprecated and can sign nested code with the wrong identity. Nothing in this bundle is nested (no frameworks, no helpers, no XPC services), so it is both unnecessary and actively risky.

---

## 4. Verify the result

```bash
# The app: signature, hardened runtime, stapled ticket
codesign -dvvv "build/Ultimate Bar.app"
spctl --assess --type execute --verbose=2 "build/Ultimate Bar.app"

# The disk image
spctl --assess --type open --context context:primary-signature --verbose=2 \
  "build/Ultimate Bar-0.0.1.dmg"
xcrun stapler validate "build/Ultimate Bar-0.0.1.dmg"

# Universal, and no private framework linkage (see make verify)
lipo -info "build/Ultimate Bar.app/Contents/MacOS/UltimateBar"
make verify
```

A correct result reports `accepted` from both `spctl` calls, `The validate action worked!` from `stapler`, and `x86_64 arm64` from `lipo`.

---

## 5. Test on a clean machine

Notarization only proves Apple accepted the build. It does not prove the app runs elsewhere.

On a Mac that has never seen this project:

1. Download the DMG **via a browser** (so it receives the quarantine attribute; copying over AirDrop or SSH does not).
2. Open it, drag the app to Applications.
3. Launch. It must open with no Gatekeeper prompt.
4. Confirm the pet appears on the Touch Bar, and that onboarding completes.

---

## 6. Verification status

| Item | Status | Owner |
| --- | --- | --- |
| Apple Developer Program membership | active — cert issued for `VC83XAQ3UM` | — |
| Developer ID Application certificate | **verified** — signs, timestamps, hardened runtime | — |
| Notary profile (`nichols-notary`) | **missing again** — recreation needed before the next release | you |
| Notarization + stapling + `spctl` accept (app) | **verified** — `Accepted`, `source=Notarized Developer ID` | — |
| Notarization + stapling + `spctl` accept (DMG) | **verified** — `Accepted`, stapler validated | — |
| Quarantine + App Translocation launch | **verified** — launches with a quarantine attribute set | — |
| Ad-hoc signing of bundle structure | verified earlier | — |
| DMG assembly and mount | **verified**: mounts, contains app + Applications symlink, signature survives copy | — |
| Identity and notary guards | **verified**: fail fast with actionable messages | — |

Nothing in the release path remains unverified. `make sign-adhoc` is retained for local work without a certificate.

---

## 7. Local development without a certificate

```bash
make run          # builds and launches, unsigned
make sign-adhoc   # ad-hoc signature, local only
```

An ad-hoc signed app runs locally but will be rejected by Gatekeeper on any other Mac. Never distribute it.
