# M8 Release prep

- **Status:** In progress (PR 1 merged, PR 2 open)
- **Approved by:** FINUSAM on 2026-12-03 (the planning checklist, the owner's answers and the wireframes); each PR's steps by the owner's "Proceed"
- **Branches / PRs:** plan and wireframes `docs/m8-plan`; PR 1 `feat/m8-icon-splash-privacy` (#59, About part of #60); PR 2 `chore/m8-release-signing` (#61); PR 3 `docs/m8-play-listing` (#60, rest of #59); close-out; release (#63)
- **PRD sections:** 2, 3, 13, 16
- **Acceptance tests:** AT-121 to AT-124 (4 rows: 3 Must, 1 Should, all checked by the founder)
- **Wireframes:** [`docs/design/m8-release/`](../design/m8-release/) (frames 1 to 10, approved 2026-12-03)
- **Test devices:** OnePlus Nord 5 (the owner's phone, real data); Samsung Galaxy A15 (SM-A155F, Android 16), spare, no real data

## Owner decisions for M8

Settled on 2026-12-03. Each answer is also a comment on its issue; the design choices are in the [design README](../design/README.md#m8-release-prep).

1. **No Play Console account yet (#62).** The owner creates a personal account during M8. Google's rule for personal accounts created after 13 Nov 2023 applies: before a public release, a closed test needs 12 testers opted in for 14 continuous days (PRD 2, stage 3). The 3 stage-2 testers can install from a testing track before that.
2. **Privacy policy on GitHub Pages (#60),** at `finusam.github.io/SAHAI/privacy`. Turning Pages on is a repo setting: the owner does it, or Claude with the owner's approval.
3. **Full policy text in the app (#60):** About gets a Privacy policy row that opens the whole policy, readable offline, with the web address shown (frames 6 and 7). This meets AT-122's "linked in the app".
4. **The policy gives the feedback email address** as its contact. This is an exception, for the privacy policy only, to plan 0009's decision 9 that the address isn't repeated in the docs. The in-app page takes it from the existing constant in the code.
5. **Icon B (#59):** the S in a tick circle, teal and off-white, with a monochrome layer for themed icons (frame 1).
6. **Start-up screen in hand-written Android XML (#59),** with no new package (frames 4 and 5).
7. **The owner uploads the `.aab` to Play Console by hand (#61).** A `v*` tag on `main` builds and signs in GitHub Actions and attaches the `.aab` and `.apk` to a GitHub Release. No Play service-account key and no upload action. The only secrets are the upload key and its passwords, which the owner creates and sets.
8. **The second phone brand for #76 is the Samsung A15.** AT-050 to AT-058 are repeated on it with the 0.8.0 release build.
9. **#80 waits until after v1.**

Also:

- **No PRD edit is needed.** PRD 16's M8 row names the icon, store listing, privacy policy, Data safety form and a Play testing track, and AT-121 to AT-124 check them. Every choice above sits inside that.
- **No new package or Android permission is expected.** The icon and splash are XML resources. The privacy page is a plain Flutter screen. The release workflow uses the actions CI already uses, plus the `gh` command that GitHub's runners include. If anything else turns out to be needed, it comes to the owner first with its licence and upkeep.
- **No database change.** M8 doesn't touch the schema.
- **Three PRs,** matching the approved planning checklist, each leaving `dev` working. The close-out (results on the test sheet, this plan, `CLAUDE.md`) is a docs-only PR after the owner's checks, as M7's #58 was, because AT-121 can only be checked once the tagged build is on a Play testing track.

## Estimate

| Part | Estimate | Main uncertainty |
|---|---|---|
| PR 1: icon, start-up screen, About and privacy page | 2 sessions | Turning the wordmark in `brand/logo.png` into a clean vector for the start-up screen. If the trace isn't clean, the owner sees it before the PR, and the fallback is a hand-drawn wordmark |
| PR 2: signing, tag workflow, decision record | 1 session, plus the owner's steps | The owner's phone: see the note on signing keys below. The workflow can only be tried for real with a tag, so it is tested first on a throwaway tag such as `v0.8.0-rc1` |
| PR 3: privacy policy page, Data safety answers, listing text and graphics | 1 to 2 sessions | Screenshots need the 0.8.0 release build on the spare Samsung with sample data |
| Owner: Play Console account, listing, testing track, testers | Days, mostly waiting | Google's identity check for a new account can take several days |

## Checklist

**Plan** (`docs/m8-plan`)

1. [x] Read PRD 2, 3, 13 and 16, the tech plan (permissions, signing and release, CI), and AT-121 to AT-124
2. [x] Owner's answers on #59 to #62, #76 and #80, recorded on each issue
3. [x] Wireframes (10 frames) approved by the owner; PNGs in `docs/design/m8-release/`, choices in the design README
4. [x] No PRD edit needed (see above)
5. [x] This plan. Correct #59 to #63 to match it

**PR 1: icon, start-up screen, About and privacy page** (`feat/m8-icon-splash-privacy`, #59 and #60, merged as #115)

6. [x] Icon B as adaptive-icon vector layers: `ic_launcher_foreground.xml` (circle and S), the teal background in `colors.xml`, and a `monochrome` layer in `mipmap-anydpi-v26/ic_launcher.xml`. `minSdk` is 26, so the old `mipmap-*dpi/ic_launcher.png` files are never used: replace them with renders of B rather than delete them, so nothing changes if `minSdk` ever drops. The notification icon (`ic_stat_sahai`) stays as it is
7. [x] The wordmark as a vector drawable, traced from `brand/logo.png` without the tagline or paper texture. Shown to the owner as a picture before it goes into the PR (drawn by hand instead of traced: see Changes to the plan, 2026-12-04)
8. [x] Start-up screen (frames 4 and 5): `values-v31/styles.xml` sets `windowSplashScreenBackground` to teal, `windowSplashScreenAnimatedIcon` to icon B and `windowSplashScreenBrandingImage` to the wordmark; `launch_background.xml` for Android 8 to 11 draws the wordmark centred on teal. Same for the night theme, so dark mode doesn't flash white
9. [x] About (frame 6): a Privacy policy row, "What Sahai keeps, and where", above Open-source licences
10. [x] Privacy page (frame 7): the full text, with the date of the 0.8.0 release, the web address, and the feedback address from the existing constant. Text only, no web view and no link that opens a browser, so the app stays fully offline
11. [x] Tests: widget tests for the About row and the privacy page (opens, scrolls, every section present, shows the address constant, works at the largest font and passes the accessibility checks); `AT-122 About links the privacy policy`. The icon and start-up screen are checked on the phones (AT-124)
12. [x] Version 0.8.0+8; `flutter analyze`, `dart format`, `flutter test` clean and the APK builds; `README.md`, `CHANGELOG.md`, design README and this plan; tick #59 and #60's tasks that are done; open PR 1 listing the phone checks

**PR 2: signing and the tag workflow** (`chore/m8-release-signing`, #61)

13. [x] Owner, before the PR: decide how the OnePlus moves to the new signing key (see the note below). Nothing in this PR is installed on the OnePlus until that's decided
14. [x] `android/app/build.gradle.kts`: a `release` signing config read from `key.properties` locally, or from environment variables in CI. When neither exists (a contributor's machine, PR CI), release builds keep using the debug key, so `flutter build apk` and CI keep working. `key.properties`, `*.jks` and `*.keystore` are already in `.gitignore`
15. [x] `.github/workflows/release.yml`, run on `v*` tags only: the same Flutter and Java setup as CI, then analyze and test, decode the keystore from a secret into the runner's temp folder, `flutter build appbundle` and `flutter build apk`, check the bundle is signed with the upload key, and create a GitHub Release with the `.aab` and `.apk` using `gh`. Write permission only for that job. The keystore and passwords never reach the log or the build outputs. PR CI (`ci.yml`) is unchanged
16. [x] Decision record 0010: upload key with Play App Signing, the tag workflow, hand upload, where the key lives and how it's backed up, and what happens if it's lost (Play's upload key reset)
17. [x] Tech plan (signing and release, CI), `CONTRIBUTING.md` (how a release is cut), `README.md`, `CHANGELOG.md`, this plan; open PR 2
18. [ ] Owner: create the upload keystore with `keytool` on the PC (Claude gives the command; the owner types the passwords), keep two copies off the repo, and add the four repository secrets. Claude never sees the keystore or the passwords
19. [ ] Try the workflow on a throwaway tag (`v0.8.0-rc1`), check its Release, then delete that tag and Release with the owner's approval

**PR 3: privacy policy page, Data safety and the listing** (`docs/m8-play-listing`, #60 and #59)

20. [ ] The hosted privacy policy: the same text as the in-app page, as a plain HTML page in the folder GitHub Pages will publish. The folder and Pages setting are proposed in the PR, and the owner turns Pages on or approves Claude doing it. The page goes live when `dev` reaches `main` at the release
21. [ ] Data safety answers in `docs/release/data-safety.md`, taken from the tech plan and the manifest: no data collected, no data shared, no internet permission, Android's backup handled by Google. Each answer says why (AT-123)
22. [ ] Listing text in `docs/release/play-listing.md`: name, short description, full description from frame 10's outline, category, contact, and the content-rating answers
23. [ ] Graphics in `docs/release/`: the 512 px icon, the 1024 x 500 feature graphic (frame 8, with the real wordmark), and the five screenshots with captions (frame 9). Screenshots are taken on the Samsung from the 0.8.0 build with made-up sample data
24. [ ] `README.md`, `CHANGELOG.md`, this plan; tick #59 and #60; open PR 3

**Release and close-out**

25. [ ] Owner: release PR `dev` → `main` (merge commit) and tag `v0.8.0`; the workflow attaches the signed `.aab` and `.apk` to the GitHub Release
26. [ ] Owner: create the Play Console account and pass its checks (#62), create the app, fill in the listing, Data safety and content rating from PR 3, upload the `.aab` to a testing track, and invite the 3 stage-2 testers
27. [ ] Owner: AT-121 to AT-124 on the phones and in Play Console; #76 (AT-050 to AT-058) on the Samsung with the 0.8.0 release build. Before any install on the OnePlus, run `adb shell bmgr backupnow com.finusam.sahai`
28. [ ] Close-out docs PR: results on the test sheet, this plan, `CLAUDE.md` status; close #59 to #62 and #76
29. [ ] Owner: the 3 testers' verdicts (PRD 2, stage 2) on #63. Stage 3 (12 testers for 14 days) and the `v1.0.0` tag follow when the owner decides

## Changes to the plan

- 2026-12-04 (PR 1, within the approved checklist): the wordmark (step 7) is drawn by hand as round-capped strokes rather than traced, because no tracing tool is installed and installing one would need the owner's approval; the letters are simple strokes. The owner was sent a picture of it next to `logo.png`. No phone was connected when PR 1 was opened, so the release build's check on the spare Samsung (screenshots of About, the privacy page, the icon and the start-up screen) is added to the PR once one is.
- 2026-12-04 (PR 1, within the approved checklist): the release build on the spare Samsung A15 (Android 16) showed two faults, each fixed with a test that failed first. The Android 12+ splash stretched the wordmark to fill its 200 x 80 dp branding box, so `splash_branding.xml` pads it to exactly that size. About and the privacy page set their own list padding, which left the privacy page's last line under the navigation bar, so both lists now sit in a `SafeArea`. After the fixes the Samsung shows icon B in the app drawer, the splash with an unstretched wordmark, About with icon B and the Privacy policy row, and the whole policy. The Android 8 to 11 start-up screen hasn't been seen on a phone: both test phones run Android 16.
- 2026-12-04 (PR 1, owner approved the added steps): the onboarding Welcome screen (M7 frame 1) still showed the old teal "S" square, so it now shows icon B at 64 dp like About, with a widget test that failed first. Checked by that test only, not reinstalled on the Samsung.
- 2026-12-04 (step 13, owner): leave the OnePlus as it is. It stays on debug-signed builds from the owner's PC, which gets no `key.properties`, and on-phone testing happens on the spare Samsung from now on. Recorded in decision record 0010.
- 2026-12-04 (PR 2, approved with the PR 2 checklist): reading the Flutter tool's source showed it uninstalls the app when an install fails, even with `--no-uninstall`, so `CLAUDE.md` and the README gain a rule: never run the on-phone suite over a build signed with a different key. The release workflow also accepts a pre-release tag (`v0.8.0-rc1`) on `dev` as a GitHub pre-release, so step 19 can run before the release, while a release tag must be on `main` and match `pubspec.yaml`. Checked on the PC: a build with no key is debug-signed, a build with a throwaway key (deleted afterwards) signs the `.aab` and `.apk` with it and passes the workflow's signature check, and a keystore without its passwords fails the build.

## Notes for whoever picks this up

- **Moving the owner's phone to the new signing key can lose data** (settled at step 13: the OnePlus stays on debug-signed builds; see decision record 0010). The OnePlus runs 0.7.0 signed with the PC's debug key. A build signed with the upload key, or by Google through Play App Signing, can't be installed over it: Android requires uninstalling first, which deletes the data on the phone. Restoring from Google backup is unlikely to help, because Android normally restores a backup only into an app signed with the same key (not yet checked). Sahai has no export until Phase 2. Options to bring to the owner at step 13 include: keep the debug-signed build on the OnePlus for now and test the Play build on the Samsung; or add a small one-time export and import before switching. Never install a differently signed build on the OnePlus as a surprise.
- **The upload key must never be lost or committed.** Losing it isn't fatal with Play App Signing (Google can reset the upload key), but it costs days. Keep it and its passwords in two places off the repo.
- **The listing must not promise what v1 doesn't do.** No AI, voice or sync claims. The Data safety answers must match the manifest exactly: if a permission or package changes later, they change too.
- **The 12-tester rule** means a public release is at least 14 days after the closed test starts with 12 opted-in testers. Line them up early (#62).
- **On-phone tests:** only `flutter test integration_test --no-uninstall`, after warning the owner; never `flutter drive` on the OnePlus; reinstall the release build with `adb install -r`.
