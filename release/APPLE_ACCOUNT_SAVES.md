# Apple-login progress saves

Activated in the existing Firebase project with owner approval on 2026-11-23.
The signed test-ad release is installed on iPhone (Vardan). The owner completed
Apple sign-in and confirmed the account-save status. The live Firestore console
confirmed the progress JSON and server timestamp, and the owner confirmed that
reopening keeps the sign-in and progress intact. Cross-device restore, offline
retry, sign-out and account deletion still need physical-device QA.
Do not upload an earlier iCloud archive for this implementation.

Players can choose **Sign in with Apple** on iPhone/iPad. Firebase Authentication
maps the Apple identity to a Rollrise account. Cloud Firestore stores that
account's progress. This does not use the player's personal iCloud storage.
The game continues saving locally when signed out or offline.

- Existing Firebase project: `gilt-ead46`
- Apple team: `WXQR9NX4JT`
- iOS bundle ID: `com.giltarcade.balanceArcade`
- Account marker: `players/{firebaseUid}`
- Save: `players/{firebaseUid}/progress/current`
- Account fields: `schema`, server-generated `createdAt`
- Save fields: `schema`, versioned JSON `snapshot`, random `revision`,
  `baseRevision`, server-generated `updatedAt`
- Snapshot limit: 262,144 UTF-8 bytes; snapshot field is excluded from indexes
- Apple identity only; no requested name/email scopes and no custom analytics UID
- Client app contains no Apple private key or Firebase service-account credential

The shared sync engine preserves local saving and validates downloaded saves.
A fresh local install restores a signed-in account's existing save. Competing
device/account changes require a preview and confirmation. Server transactions
and rules reject stale revisions. Coin balances are not added or maximized.
Live runs are never replaced by an incoming account save.

Sign-out preserves local progress and stops account uploads. Account deletion
requires confirmation and fresh Apple authentication, deletes the Firestore
save and account marker together, revokes the Apple authorization, and deletes
the Firebase Auth user. Local progress remains, as the confirmation explains.
A durable deletion marker pauses uploads after interrupted deletion; retry is
available in the app. Missing account markers prevent automatic save recreation.

## Local verification

- Flutter unit/widget tests: `test/cloud_progress_test.dart`,
  `test/account_sign_in_test.dart` and existing backup/tutorial suites.
- Firestore rules: `backend/test/firestore.test.mjs` uses only the local
  `demo-rollrise` emulator, never the live project.
- Run emulator tests with Node and Java 21 using
  `firebase emulators:exec --config backend/firebase.emulators.json --project
  demo-rollrise --only firestore 'node --test backend/test/*.test.mjs'`.
- Firebase plugins use Swift Package Manager; no CocoaPods switch.
- Latest full suite: 998 passed, 0 failed; 18 emulator rules tests passed.
  Static analysis is clean and the unsigned iOS release build succeeds (78 MB).
- Initial owner-console inspection found Spark, unused Authentication and no
  Firestore database. After specific owner approval, Apple Authentication was
  enabled and the default Standard Firestore database was created in Frankfurt
  (`europe-west3`) with production-mode deny-all defaults. The tested rules were
  then published, and all `progress.snapshot` indexes were disabled. The Spark
  plan was retained; no billing upgrade or App Store upload was performed.
- Live unauthenticated Firestore access returns 403 PERMISSION_DENIED.
- Apple Services ID: `com.giltarcade.balanceArcade.signin`, linked to the
  Rollrise primary App ID. Callback:
  `https://gilt-ead46.firebaseapp.com/__/auth/handler`.
- Apple key ID: `F7WJP8YBK8`, Sign in with Apple only, scoped to the Rollrise
  primary App ID. The private key was transferred to Firebase's provider
  configuration without printing it. Its restricted temporary download was
  removed afterward; no private key is retained in the project or app.
- Signed device app: `build/ios/apple-account-device/Runner.app`; Apple sign-in
  entitlement and strict signature verification pass. Its compiled rewarded-ad
  unit is Google's test unit. Generated iOS configuration was restored to
  production defaults after making this separate device copy.

## Setup and remaining release checks

Steps 1–5 below are completed with the owner's explicit activation approval.
Step 6 has passed first save and reopen on the connected iPhone; the remaining
physical-device cases are still pending. The current local archive and Privacy
Report in step 7 are complete; public-policy and final disclosure review remain.

Current production archive:
`build/ios/archive/Rollrise-0.13.7-25-20261123-r5-apple-account.xcarchive`.
Strict signature checks pass, the real rewarded-ad unit is compiled with the
Google test unit absent, and all 33 packaged privacy manifests parse. The
aggregate report was exported and visually checked:
`artifacts/ios-release-2026-11-23/Rollrise-0.13.7-25-PrivacyReport-r5-apple-account.pdf`.
It reports account-linked Gameplay Content/User ID for the save flow and the
new Auth/Firestore SDK diagnostics alongside existing SDK disclosures. No
reported manifest errors; final configuration-specific ASC labels are pending.

1. Inspect existing Firebase Authentication providers, Firestore databases,
   locations, rules and billing plan. Preserve unrelated existing services.
2. Enable Sign in with Apple on the existing Apple App ID. Configure the Apple
   provider in Firebase Authentication. Native authentication requires the app
   capability; authorization-code revocation for deletion also requires the
   appropriate Apple OAuth credentials in Firebase.
3. If needed, create an Apple Services ID (proposed:
   `com.giltarcade.balanceArcade.signin`) associated with the Rollrise primary
   App ID, using Firebase's displayed callback URL. Create an Apple sign-in key
   scoped to Rollrise and store it only in Firebase's provider configuration.
   Do not commit, print or bundle the private key. The owner handles passwords,
   verification and any legally binding agreements.
4. Use an existing suitable Firestore database or obtain approval for its
   permanent location before creating one. Do not enable billing or upgrade
   the project's plan without explicit authorization.
5. Review and deploy owner-only rules and the snapshot index exemption. If the
   existing database has other data/rules, merge and test the narrow save paths;
   do not replace unrelated access rules blindly. No public/test-mode rules.
6. Sign/install a release build with test ads. The owner completes Apple's
   interactive sign-in. Verify upload/read/relaunch and a same-account restore
   on a second Apple device. Verify guest/offline behavior and sign-out.
7. Refresh the signed release archive and aggregate Privacy Report. Review
   final account-linked Gameplay Content/User ID disclosures, SDK collection,
   public policy and optional-login App Review notes before any upload.

The superseded CloudKit container and development schema are not used by this
code. Its first device save was rejected by Apple's personal-storage quota, and
its schema was never deployed to Production. Do not delete that external
container or its schema as routine cleanup.

Firebase references:
- https://firebase.google.com/docs/auth/flutter/federated-auth#apple
- https://firebase.google.com/docs/auth/flutter/federated-auth#revoke-apple
- https://firebase.google.com/docs/firestore/security/rules-conditions
- https://firebase.google.com/docs/firestore/manage-data/transactions
