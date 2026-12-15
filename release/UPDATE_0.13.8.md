# Rollrise 0.13.8 (27) — iOS update

Prepared December 15, 2026 from the current source. This file records local
preparation; it does not claim an App Store upload, review, or device QA result.

## Production configuration

- Bundle ID: `com.giltarcade.balanceArcade`.
- Run and Archive use Release, with the existing Apple development team.
- `GILT_DEVICE_TEST_COINS=false`, `GILT_UNLOCK_ALL_LEVELS=false`, and
  `AD_TEST_MODE=false`. Release code also ignores both developer access flags.
- Normal saved wallet and earned-star level progression remain active. Test
  wallet data stays separate and is excluded from account saves.
- Existing production iOS rewarded-ad unit and UMP consent flow are retained.
- Optional Sign in with Apple / Firebase account saves remain configured.
- Winter Arcade starts December 14, 2026 UTC and stops new entries at
  January 8, 2027 00:00 UTC. Earned cosmetics remain owned afterward.

## Included changes

Merge rewarded continue and coin doubling, improved levels 80–100 with spring
bars and moving-hole separation, animated persistent mode selection, daily visit
streak reset after a missed UTC day, consistent Daily full-screen navigation,
and the seasonal Winter Arcade menu, cosmetics, and challenge.

## Rebuild

```sh
python3 scripts/release_check.py --platform ios
flutter analyze --no-pub
flutter test --no-pub
flutter build ios --config-only --release --no-pub --dart-define=GILT_DEVICE_TEST_COINS=false --dart-define=GILT_UNLOCK_ALL_LEVELS=false --dart-define=AD_TEST_MODE=false
```

Use `ios/Runner.xcworkspace` for Xcode. Archive for a generic iOS device with
Release configuration. Export with App Store Connect distribution and version
management disabled to preserve 0.13.8 (27). `release/STORE_COPY.md` contains the
update text. Check the current App Store Connect version before selecting and
submitting this build; the prior local submission record is 0.13.7 (26).

## Final device checks

On the signed candidate, verify normal wallet/locked levels, all three modes,
Merge ad outcomes, Daily claims/navigation, sign-in/save/delete, and winter
expiry. Widget tests do not replace native device checks. Prior physical-device
results and waivers are historical; this candidate has not been tested on the
phone by this preparation task.

## Preparation result — December 15, 2026

- Signed Release archive built successfully; `codesign --verify --deep --strict`
  passed. Bundle version is 0.13.8 (27), with 33 bundled privacy manifests.
- Production rewarded unit present; Google sample iOS rewarded unit absent.
- 1,091 Flutter tests passed, static analysis clean, iOS source preflight passed.
- App Store export blocked by invalid/missing Xcode account credentials and
  unavailable distribution certificate. Reconnect the Apple account in Xcode
  before distribution. No IPA, upload, or submission completed.
- Archive: `build/ios/archive/Rollrise-0.13.8-27-20261215.xcarchive`.
- Physical-device QA for this candidate has not been run by this task.

## App Store upload — December 15, 2026

After the Apple account was reconnected, Xcode Organizer successfully signed and
uploaded 0.13.8 (27). Xcode shows Uploaded to Apple and App Store Connect lists
build 27 as Processing. Missing vendor SDK dSYMs produced warnings but did not
block upload. The 0.13.8 update listing was created and saved, including the
100-level description/promo, release notes, review notes, and inherited five
iPhone/five iPad screenshots. Automatic release after approval remains selected.
The earlier local IPA export failure is superseded by the successful native
upload. Review submission awaits Apple's build processing and selection.

## Submitted for review — December 15, 2026

Apple finished processing build 27. The 0.13.8 (27) build was selected and saved,
then submitted successfully. The live review record confirms **Waiting for
Review**, with one submitted app version. Automatic release after approval is
selected, with release to all users immediately. The update is not live yet.

Submission: `59dd8bf2-3b1d-49fd-88e5-c16c3512e375`.
Review record: https://appstoreconnect.apple.com/apps/6838304208/distribution/reviewsubmissions/details/59dd8bf2-3b1d-49fd-88e5-c16c3512e375

The prior account/export blocker was resolved using Xcode Organizer after
sign-in. Missing third-party SDK dSYMs produced upload warnings, but the upload,
processing and submission succeeded. No additional physical-device QA was run.
