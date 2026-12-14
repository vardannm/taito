# Android account saves (build 27)

Build 26 remains active in the closed test and has no account-save feature.
The working tree now includes optional Google sign-in on Android, Firebase
progress sync, explicit conflict selection, sign-out, and account deletion.
Guest play and device saves remain available. Apple sign-in is retained on iOS;
Google and Apple identities are not automatically linked.

## Configuration required before release

- Enable Google in Firebase Authentication for `gilt-ead46`.
- Register the SHA-1 fingerprints of all current and supported previous Google
  Play app-signing certificates, plus the local upload certificate for sideload QA.
- Download the Android app's updated `google-services.json`. It must contain a
  web OAuth client (`client_type: 3`). The release preflight blocks the old file.
- Deploy `backend/firestore.rules` and the existing snapshot index exemption.
  Both Apple and Google sessions may access only the owning Firebase UID.
  Guests, other UIDs, unsupported providers, listing, stale revisions and
  deletion with stale authentication remain denied.
- Publish the regenerated privacy page, including the account deletion request
  instructions. Update Google Play Data Safety for optional account creation,
  authentication information, user IDs and gameplay saves, and enter the public
  deletion-request page URL.
- Verify sign-in, cancellation, restore on a second Android device, conflict
  selection, offline play, sign-out and deletion on a Play-installed candidate.
  Unit and emulator tests do not verify real Google OAuth or Play signing.
- Build and sign 27 after updating the Firebase configuration, then upload it to
  the existing closed test. Do not describe build 26 as having cloud saves.

The 12 tester addresses are Play test eligibility only. They are not imported as
Firebase users; a player becomes a Firebase user by explicitly signing in.
