# Rollrise privacy release preparation

Status: current policy is published and public URLs verified. The Apple-account archive's aggregate Privacy Report was generated and visually checked on 2026-11-23; all 33 manifests are byte-identical in the final corrected archive. iOS European, US and Apple tracking-choice messages are published. All nine App Store Connect privacy categories were completed; the owner published the final certification on 2026-11-24 and the Published status was verified.

## Policy and app access

`assets/privacy/policy.json` is the source for both the offline Settings > Privacy Policy screen and the public HTML page. The locally prepared policy uses the owner's supplied publisher/contact and the existing HTTPS policy URL. The public hosted page still needs an approved update and verification against this draft.

Once supplied:

1. Fill `publisher`, `contactEmail`, and `publicUrl` with the actual publisher, monitored email, and intended HTTPS policy URL.
2. Confirm the policy describes the final ads and analytics configuration. Firebase is now configured for Android and iOS in `gilt-ead46`; live collection and final SDK manifests still require device verification.
3. Run `python scripts/privacy_policy.py` to regenerate `release/privacy-policy.html`. Upload that file to the chosen public host. It has no scripts, trackers, fonts from external servers, or cookies of its own. The hosting provider's access logs still need to be considered separately.
4. Open the URL without signing in and verify its content on mobile. Enter the same URL in App Store Connect > App Privacy > Privacy Policy.
5. Run `python scripts/privacy_policy.py --check` and rebuild the app to bundle the updated policy. A passing local check does not verify hosting or App Store submission.

The bundled policy is readable offline. Google policy addresses are selectable and have explicit Copy link buttons; there is no new browser/URL SDK dependency.

## Data inventory and App Store Connect worksheet

Apple's labels include third-party SDK practices. A local save file alone is not off-device collection. Do not select **Data Not Collected**: Firebase analytics is now configured, and rewarded ads can process data even with test units.

| Feature | Current behavior | Disclosure action |
| --- | --- | --- |
| Progress, records, coins, equipment, achievements and settings | Local SharedPreferences; on iOS, optional Sign in with Apple plus Firebase Authentication and Cloud Firestore saves | Include the Firebase account-save flow when reviewing Gameplay Content and User ID, linked to identity for App Functionality, not tracking; account for device backups separately |
| Friend challenges | Name and result in a manually copied code; imports and friend list local | No automatic upload; reassess if online sharing/rankings are added |
| Manual progress backups | Explicit clipboard copy and pasted import, optional fallback beneath Apple account-save controls on iOS | Manual exports are not uploaded automatically; the separate signed-in Firebase save flow is described above |
| Optional playtest recording | In memory, max 1,000 events, explicitly copied report | No automatic upload; if collected from testers by support, review the support data flow |
| Google Mobile Ads | UMP-gated optional rewarded revive or run-coin doubling; real Android IDs in release, sample units in QA | Include the SDK's collection even when no game account exists. Final configuration determines purposes, linkage and tracking |
| Firebase Analytics | Starts disabled; saved choices or the existing regional default determine collection; sharing control is in Options > Privacy Policy; saved choices are respected; live reporting not yet verified | Include SDK collection and gameplay usage in App Store privacy and Google Play Data Safety disclosures; verify final configuration, linkage, tracking, and consent |

For an ads-enabled candidate, start with **Yes, data is collected from this app**, then review these categories against the exact native SDK's manifests and Xcode's aggregate Privacy Report:

| App Store category | Why it needs review | Purposes to verify |
| --- | --- | --- |
| Coarse Location | Google can infer approximate location from IP | Third-Party Advertising, Analytics |
| Device ID | Advertising/app/device identifiers | Third-Party Advertising, Analytics |
| Advertising Data | Ads seen and ad events | Third-Party Advertising, Analytics |
| Product Interaction | Views, taps, launches and SDK interactions | Third-Party Advertising, Analytics |
| Crash Data | Ad SDK crash diagnostics | App Functionality, Analytics; advertising use where applicable |
| Performance Data | Ad SDK performance measurements | App Functionality, Analytics, Third-Party Advertising where applicable |
| Other Diagnostic Data | Include if identified in the final SDK report | Match its declared uses |

These are candidate answers, not submitted or verified final labels. For **each** selected category, answer purposes, **linked to the user**, and **used for tracking** using the final SDK configuration/report. Optional login and no IDFA permission do not by themselves establish that data is unlinked or that tracking is absent. If identifiers/data are joined across companies for ads or measurement, apply Apple's tracking definition and ATT requirements. UMP consent and required privacy options are integrated separately from the policy screen. Publishing AdMob messages and native-device verification remain pending. ATT is not implemented. Device QA uses Google's test rewarded-ad unit; production archives must be checked for the real iOS unit with test mode off.

Firebase Analytics is now configured. Review its automatically collected device/app data, identifiers, and logged gameplay events (`mode_selected`, `run_started`, `run_finished`, `shop_opened`, including mode/control/level/practice, score, outcome and duration). Evaluate Product Interaction and Gameplay Content, and the SDK's identifiers and other collection, against Google's guidance. Final labels and Google Play Data Safety answers must include this data flow.

## App and dependency manifests

`ios/Runner/PrivacyInfo.xcprivacy` is included in the Runner Resources build phase. It declares UserDefaults reason **CA92.1**, for Rollrise's app-owned records/settings. It deliberately does not assert an app-wide `NSPrivacyTracking=false` or replace Google/Firebase collection declarations with empty arrays. A required-reason declaration is not a privacy label or consent mechanism.

The cached `shared_preferences_foundation` package includes its own manifest and Swift Package resource declaration. Google Mobile Ads and Firebase use native Swift packages resolved on the Mac. Flutter/framework manifests and transitive SDKs must remain in the final app, including the newly added Firebase Authentication and Firestore dependencies. Earlier CloudKit archive reports are superseded.

On the release Mac:

1. Resolve native dependencies and archive the exact release build with Xcode/Flutter.
2. In Xcode Organizer, use **Generate Privacy Report** for that archive and save the report with release evidence.
3. Inspect the archive's Runner.app and embedded bundles/frameworks for `PrivacyInfo.xcprivacy`; confirm the app manifest and manifests for all SDKs Apple requires are packaged. Verify plist validity with `plutil -lint`.
4. Reconcile SDK data types, tracking domains, and API reasons with the intended configuration and worksheet. Fix missing/invalid SDK manifests by updating the dependency or its packaging; do not delete vendor manifests or blindly copy unrelated reason codes.
5. Validate/upload the archive and resolve Apple's privacy validation messages. Complete the App Privacy answers in App Store Connect and verify the resulting product-page labels.

Public contact, hosted policy, consent-message configuration, archive signature,
manifest checks and App Store Connect privacy responses are completed.
App upload/submission is on hold while the owner checks the final phone build.
Native consent/ATT delivery and remaining physical-device cases are unverified;
do not mark unperformed checks passed. The owner previously waived manual QA,
then requested one final phone build before release on 2026-11-24.

## Official references

- [Apple App Privacy Details](https://developer.apple.com/app-store/app-privacy-details/)
- [Apple privacy-policy review requirement](https://developer.apple.com/app-store/review/guidelines/#privacy)
- [Apple required reason API categories and reasons](https://developer.apple.com/documentation/bundleresources/app-privacy-configuration/nsprivacyaccessedapitypes/nsprivacyaccessedapitype)
- [Apple third-party SDK requirements](https://developer.apple.com/support/third-party-SDK-requirements/)
- [Google Mobile Ads disclosure guide](https://developers.google.com/admob/ios/privacy/data-disclosure)
- [Firebase App Store disclosure guide](https://firebase.google.com/docs/ios/app-store-data-collection)
