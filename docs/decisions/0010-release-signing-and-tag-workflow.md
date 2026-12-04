# 0010: Upload-key signing, a tag-triggered release workflow, and a hand upload to Play

- **Status:** Accepted
- **Date:** 2026-12-04
- **Decided by:** FINUSAM
- **Related:** M8 Release prep, PRD 2 and 16, AT-121, #61, plan [0010](../plans/0010-m8-release.md) steps 13 to 19

## Context

Google Play needs an Android App Bundle (`.aab`) signed with a key the developer holds. Until M8, release builds were signed with the debug key of whichever PC built them. The owner chose (plan 0010, decision 7) to upload the bundle to Play Console by hand: no Play service-account key and no upload action, so the only secrets are the signing key and its passwords.

Two facts about signing keys shape the rest:

- **Android won't update an app with a build signed by a different key.** The old app has to be uninstalled first, and that deletes its data. Sahai has no export until Phase 2, so on a phone with real data that loss is permanent. Whether a Google backup restores into a differently signed app isn't checked; Android normally restores only into an app signed with the same key.
- **Flutter uninstalls for you when an install fails.** The Flutter tool's Android installer (`android_device.dart`, read on 2026-12-04) prints "Uninstalling old version..." and uninstalls the app if installing fails, even with `--no-uninstall`. So `flutter test integration_test` on a phone whose Sahai was signed with another key silently deletes that phone's data.

The owner's OnePlus runs 0.7.0, signed with the debug key of the owner's PC, and holds the owner's real tasks.

## Decision

1. **Upload key with Play App Signing.** The owner creates one upload keystore with `keytool`, keeps two copies off the repo, and registers it with Play Console when creating the app. Google holds the app signing key that phones see.
2. **Gradle signs release builds with the upload key only when one is given**: from `android/key.properties` on a PC, or from the `SAHAI_UPLOAD_*` environment variables in the release workflow. Without either, release builds keep the debug key, so PR CI and contributors' builds work unchanged. A keystore named without its passwords fails the build rather than falling back to the debug key.
3. **The owner's PC has no `key.properties`.** Builds made there stay signed with its debug key, so they keep installing over the OnePlus with `adb install -r`. Only the release workflow holds the upload key.
4. **The OnePlus stays on debug-signed builds, and on-phone testing moves to the spare Samsung A15** (owner, 2026-12-04). Play builds go on the Samsung and the testers' phones. The OnePlus moves to the Play build only once there's a safe way to carry its data across (the Phase 2 export, or a backup restore shown to work on the Samsung first).
5. **`.github/workflows/release.yml` runs on `v*` tags only.** It checks that the tag matches `pubspec.yaml` and, for a release tag such as `v0.8.0`, that it's on `main`. A pre-release tag such as `v0.8.0-rc1` may be on `dev`, to try the workflow, and becomes a GitHub pre-release. It runs analyze and the tests, writes the keystore from a secret into the runner's temp folder, builds the `.aab` and `.apk`, repeats CI's network-permission check, fails if either file is debug-signed or the two carry different keys, attaches both to a GitHub Release with `gh`, and deletes the keystore. Only this job can write to the repo. `ci.yml` never sees the secrets.
6. **Four repository secrets:** `UPLOAD_KEYSTORE_BASE64`, `UPLOAD_STORE_PASSWORD`, `UPLOAD_KEY_ALIAS`, `UPLOAD_KEY_PASSWORD`. The owner sets them; Claude never sees the keystore or the passwords.

## Alternatives considered

| Option | Pros | Cons | Why not chosen |
|---|---|---|---|
| Sign on the owner's PC only | No secrets in GitHub | Every release depends on one PC's setup; the PC's builds would stop installing over the OnePlus | Owner chose the tag workflow (plan 0010, decision 7) |
| Upload to Play from the workflow with a service account | No hand upload | A long-lived Google Cloud key in the repo secrets, and an extra action to approve and maintain | Owner chose the hand upload |
| Give Play the PC's debug key as the app signing key | The OnePlus could update from Play without an uninstall | The debug key's password is public (`android`) and it isn't backed up; anyone with that file could sign updates | Not safe for a published app |
| Move the OnePlus to the Play build now | The owner's own phone runs what testers run | Uninstall deletes the owner's real tasks | Owner chose to leave the OnePlus as it is |
| Add a one-time export and import first | Safe move for the OnePlus | Export is Phase 2 in the PRD; needs a PRD question and more work | Not needed while testing moves to the Samsung |

No new package, Android permission or GitHub Action: the workflow uses the same pinned actions as CI, plus `gh`, `keytool` and `apksigner`, which GitHub's Ubuntu runner already has.

## Consequences

- **Losing the upload key** isn't the end of the app: Google keeps the app signing key, and the owner can ask Play Console support for an upload key reset, which takes a few days. Two copies off the repo make that unlikely.
- **Losing the PC's debug key** (`.android\debug.keystore` in the owner's user folder) would mean the OnePlus can't take another build without an uninstall. It should be backed up alongside the upload key while the OnePlus depends on it.
- **The on-phone test suite (`flutter test integration_test --no-uninstall`) runs only on a phone whose Sahai was signed with the same debug key**, or on a phone where losing the data doesn't matter. On the Samsung, a Play or upload-signed build gets replaced by an uninstall when the suite runs; that's acceptable on a spare phone, but sample data for screenshots is lost, and the Play build has to be reinstalled from Play or with an uninstall first.
- **The workflow can only be tried for real on a tag**, so it's tried first on a pre-release tag (plan 0010, step 19), which is then deleted with the owner's approval.
- **Reversible:** deleting `release.yml` and the signing block in `build.gradle.kts` returns to debug-signed local builds. The upload key registered with Play stays registered.
