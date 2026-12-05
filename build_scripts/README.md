# build_scripts

Scripts for building and shipping HeckYeahTV.

| Script | Purpose |
| --- | --- |
| `deploy_to_appstoreconnect.sh` | Archive the iOS, tvOS and/or macOS app and upload it to App Store Connect (TestFlight). |

---

## deploy_to_appstoreconnect.sh

### Quick start

```bash
# From the repo root. Use today's date, then .1, .2, … for each build made that day.
build_scripts/deploy_to_appstoreconnect.sh -v 20261205.1 -t iOS,tvOS,macOS

# Dry run: archive + sign + export locally, nothing is uploaded.
build_scripts/deploy_to_appstoreconnect.sh -v 20261205.2 -t tvOS --no-upload

# Full help.
build_scripts/deploy_to_appstoreconnect.sh --help
```

A full three-platform run takes roughly 10–15 minutes (about 1½–2 minutes to archive each platform, plus upload time).

### Options

| Option | Required | Description |
| --- | --- | --- |
| `-v`, `--version <yyyyMMdd.N>` | Yes | Build number (`CFBundleVersion`) stamped on every platform in this run. |
| `-t`, `--targets <list>` | Yes | Comma-separated platforms: `iOS`, `tvOS`, `macOS`. Case and spaces don't matter; duplicates are ignored; platforms build in the order given. |
| `--no-upload` | No | Export the signed `.ipa`/`.pkg` locally instead of uploading. |
| `-h`, `--help` | No | Print usage and exit. Wins over every other argument. Nothing is validated or built. |

| Environment variable | Description |
| --- | --- |
| `ASC_KEY_ID` | App Store Connect API key ID. |
| `ASC_ISSUER_ID` | App Store Connect API issuer ID. |
| `ASC_KEY_PATH` | Path to the `AuthKey_<KEYID>.p8` file. |

Set all three `ASC_*` variables, or none. With none, the Apple ID signed in to **Xcode > Settings > Accounts** is used.

Exit status: `0` if every selected platform succeeded, `1` if anything failed (including bad arguments).

### Build version scheme

`yyyyMMdd.N`, e.g. `20261205.1`. `N` starts at 1 and increments for each build on the same day.

- **The marketing version is separate.** `MARKETING_VERSION` (`CFBundleShortVersionString`, currently `1.0.0`) is set in the project and is not touched by this script. Bump it in Xcode when you start a new release.
- **Why it works with App Store Connect:** each upload must have a higher build number than the last one for the same marketing version. Apple compares the dot-separated parts as integers, so `20261205.2` > `20261205.1` > `20261204.9`.
- **Leading zeros are rejected** (`.01`), because `.01` would compare equal to `.1`.
- **The old format was `yyyyMM.dd.N`** (last one: `202611.30.1`). The switch is safe because `20261205` > `202611` in the first part.
- **The same number goes on all platforms in a run.** iOS, tvOS and macOS are separate platforms in App Store Connect, so they don't collide.
- **Choosing N:** there is no automatic lookup. If you aren't sure which numbers were used today, check TestFlight in App Store Connect, or look at `~/Library/Developer/Xcode/AppStoreExports/` (one folder per build number this machine produced). Re-uploading a number that's already used fails in the upload step with a duplicate-build error. Nothing is harmed; run again with the next N.

### What the script does

1. **Help pre-scan:** if `-h`/`--help` appears anywhere, print usage and exit 0.
2. **Parse and validate arguments:**
   - The version must match `yyyyMMdd.N`.
   - The date must be a real calendar date. A date other than today only gives a warning.
   - Targets must be from the allowed list.
3. **Pick authentication:** the Xcode account or the API key.
4. **Print a banner** with the version, targets, upload flag, git commit, auth mode and output folder. It warns if the working tree has uncommitted changes.
5. **Generate `ExportOptions.plist`** in the output folder.
6. **For each platform, in order:**
   1. `xcodebuild archive` with scheme `<Platform>_HeckYeahTV`, configuration `Release`, destination `generic/platform=<Platform>`, and `CURRENT_PROJECT_VERSION=<version>`.
   2. Read `CFBundleVersion` from the archived app and stop that platform if it doesn't equal the requested version.
   3. `xcodebuild -exportArchive`, which signs for distribution and then uploads or exports. Retried once on failure.
   4. On failure, print the last 30 log lines, record the platform as failed, and continue with the next platform.
7. **Print a summary** of succeeded and failed platforms and exit 1 if any failed.

### Where things go

| What | Where |
| --- | --- |
| Archives (`.xcarchive`) | `~/Library/Developer/Xcode/Archives/<yyyy-MM-dd>/HeckYeahTV_<Platform>_<version>.xcarchive`. Also visible in Xcode > Window > Organizer. |
| Generated export options | `~/Library/Developer/Xcode/AppStoreExports/<version>/ExportOptions.plist` |
| Logs | `~/Library/Developer/Xcode/AppStoreExports/<version>/<Platform>-archive.log` and `<Platform>-export.log` |
| Exported packages / upload receipts | `~/Library/Developer/Xcode/AppStoreExports/<version>/<Platform>/` |
| Apple's detailed distribution logs | Path is printed near the end of `<Platform>-export.log` (look for `.xcdistributionlogs` under `/var/folders/…`) |

Output is kept **out of the repo on purpose.** The project lives in iCloud Drive, and archives are hundreds of MB. Old archives and exports aren't cleaned up automatically. Delete them from Organizer or Finder when you no longer need them.

### Design decisions (and why)

- **The project file is never edited.** The build number is passed as a command-line build setting (`CURRENT_PROJECT_VERSION=…`) instead of being written into `project.pbxproj`. That avoids noisy diffs and merge conflicts, and the "remember to bump the build number" commit. The value in the project (`CURRENT_PROJECT_VERSION`) is therefore stale and irrelevant for App Store builds.
- **It relies on generated Info.plists.** The app targets have `GENERATE_INFOPLIST_FILE = YES`, and their `*-Info.plist` files contain no `CFBundleVersion`, so the build setting flows into the app. If someone adds a hard-coded `CFBundleVersion` to a plist, the post-archive check catches it.
- **Signing is automatic.** `signingStyle = automatic` plus `-allowProvisioningUpdates` means Xcode creates or downloads the Apple Distribution certificate and App Store profiles as needed. The only local identity this Mac had was *Apple Development*, and the first upload still worked. Cloud-managed distribution signing handled it.
- **`manageAppVersionAndBuildNumber = false`** stops Xcode from replacing our build number during export. Don't change it.
- **`uploadSymbols = true`** so crash reports in App Store Connect and Xcode Organizer are symbolicated.
- **One platform failing doesn't stop the others.** If macOS packaging breaks, iOS and tvOS still ship.
- **Help is a pre-scan**, not a `case` in the parser, so `-v --help` or `--bogus --help` still show help.
- **Bash 3.2 compatible.** macOS ships bash 3.2, and the script must run without Homebrew. See the note at the top of the script for the empty-array expansion workaround used throughout.
- **BSD tools.** `date -j -f` and `/usr/libexec/PlistBuddy` are macOS-specific. The script will not run on Linux as-is (it couldn't build Apple platforms there anyway).

### Maintenance recipes

**Add a platform (e.g. visionOS)**
1. Make sure there is an app scheme named exactly `<Platform>_HeckYeahTV`, and that it is shared (in `xcshareddata`).
2. Add the name to `VALID_TARGETS` in the script. It must be the spelling `xcodebuild` accepts for `generic/platform=…` (e.g. `visionOS`).
3. Update the target list in `usage()` and in the Options table above.
4. Test with `--no-upload` first.

**Rename schemes or the project.** Edit the `scheme=` line in the per-platform loop and/or `PROJECT_PATH` in the Configuration section.

**Change team.** Edit `TEAM_ID` in the Configuration section. It must match `DEVELOPMENT_TEAM` in the project.

**Switch to an API key (e.g. for CI).** Create a key in App Store Connect > Users and Access > Integrations > App Store Connect API, with the *App Manager* role or higher. Download the `.p8` file (you only get one download) and store it outside the repo. Then:
```bash
export ASC_KEY_ID=XXXXXXXXXX
export ASC_ISSUER_ID=xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx
export ASC_KEY_PATH=~/.appstoreconnect/private_keys/AuthKey_XXXXXXXXXX.p8
```
Never commit the `.p8` file.

**Change the version format.** Update the regex and the `date -j -f` format in "Build version validation", plus `usage()` and this README. Make sure the new numbers still compare higher than `20261205.x` (see the version scheme section), or App Store Connect will reject them.

**Add an export option.** Add the key to the `ExportOptions.plist` heredoc. Run `xcodebuild -help` for the list of valid keys for the current Xcode version.

**Testing changes to the script**
- `bash -n build_scripts/deploy_to_appstoreconnect.sh` checks syntax.
- Exercise argument handling without building. Each of these should exit 1 with a clear error:
  ```bash
  S=build_scripts/deploy_to_appstoreconnect.sh
  $S; $S -t iOS; $S -v 20261205.1; $S -v 2026125.1 -t iOS; $S -v 20261205.0 -t iOS
  $S -v 20260230.1 -t iOS; $S -v 20261205.1 -t watchOS; $S -v 20261205.1 -t ,,; $S --bogus
  ```
- End to end without touching App Store Connect: `$S -v <today>.N -t iOS --no-upload`. Then check that the `.ipa` in the export folder has the right `CFBundleVersion` and is signed `Apple Distribution`.
- Run with `bash` explicitly at least once (`bash $S …`) to be sure nothing depends on zsh.

### Troubleshooting

Start with the log files printed by the script. For export or upload failures, Apple's `.xcdistributionlogs` folder (path near the end of `<Platform>-export.log`) has much more detail. `IDEDistributionPipeline.log` is usually where the real error is.

| Symptom | Likely cause / fix |
| --- | --- |
| macOS: `error: exportArchive productbuild failed`. The distribution log shows `"…HeckYeahTV.app" is not a valid bundle component` after a ~10 minute hang. | Transient macOS packaging failure, seen on the first deploy (2026-12-05). The archive was fine, and an identical retry succeeded. The script now retries once automatically. If it fails twice, re-run the export by hand: `xcodebuild -exportArchive -archivePath <archive> -exportOptionsPlist <output>/ExportOptions.plist -exportPath <output>/macOS -allowProvisioningUpdates`. You can also upload the archive from Organizer. A full reboot, or waiting for Spotlight indexing to settle, may help. |
| Upload fails with a duplicate / "bundle version must be higher" error | That build number was already used for this platform and marketing version. Re-run with the next `N`. |
| `Archived CFBundleVersion is 'X', expected 'Y'` | Something overrides the build number: a hard-coded `CFBundleVersion` in an Info.plist, or a target-level setting. Remove it so `CURRENT_PROJECT_VERSION` flows through. |
| Signing / "No profiles for …" / "No Account for Team" errors | Open Xcode > Settings > Accounts and make sure the Apple ID is signed in and shows team 84CS8BE5EQ. If you use an API key, check that it has enough role permissions. |
| `Unknown target` for a valid-looking name | It's not in `VALID_TARGETS`. See "Add a platform". |
| Banner warns about uncommitted changes | Commit first if you want the build to be reproducible from the printed commit hash. The build still runs. |
| Build appears in App Store Connect but not in TestFlight yet | Normal. Processing takes several minutes to an hour, and you'll get an email when it's done or if it's rejected (e.g. missing export-compliance or privacy info). |
