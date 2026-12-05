#!/usr/bin/env bash
#
# deploy_to_appstoreconnect.sh
#
# Archives the selected HeckYeahTV app targets and uploads them to App Store Connect.
# Run with -h or --help for usage.
#
# Maintainer notes live in build_scripts/README.md (how it works, design decisions,
# how to add a platform, troubleshooting). Read that before changing this file.
#
# Compatibility: this must run on the bash that ships with macOS (3.2). That rules out
# associative arrays, ${var,,} lowercasing, mapfile, etc. It also means empty arrays
# must be expanded as ${ARR[@]+"${ARR[@]}"} or ${ARR[*]-default}, because under
# `set -u` bash 3.2 treats "${ARR[@]}" on an empty array as an unbound variable.
#

# -e: stop on any unhandled error, -u: error on unset variables, -o pipefail: a pipeline
# fails if any command in it fails. xcodebuild failures are handled explicitly below
# (inside `if !`), so one platform failing does not abort the remaining platforms.
set -euo pipefail

# MARK: - Configuration
#
# Everything project-specific lives here. If the project, team or schemes change, this is
# the first (and usually only) place to edit.

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
PROJECT_PATH="${PROJECT_ROOT}/HeckYeahTV.xcodeproj"
CONFIGURATION="Release"
TEAM_ID="84CS8BE5EQ"

# Each entry is used in three ways, so the names must match exactly:
#   1. What the user types after -t (matched case-insensitively).
#   2. The scheme name: "<target>_HeckYeahTV" (e.g. tvOS_HeckYeahTV).
#   3. The xcodebuild destination: "generic/platform=<target>" (iOS, tvOS, macOS are
#      the names xcodebuild expects).
VALID_TARGETS=("iOS" "tvOS" "macOS")

# Values filled in by argument parsing.
BUILD_VERSION=""
TARGETS_ARG=""
UPLOAD=true

# MARK: - Helpers

# Prints the help text. Keep this in sync with the options handled in "Argument parsing"
# and with build_scripts/README.md. $(date ...) makes the examples show today's version.
usage() {
    cat <<EOF
Usage: $(basename "${BASH_SOURCE[0]}") -v <build-version> -t <targets> [--no-upload]
       $(basename "${BASH_SOURCE[0]}") -h | --help

Archives the selected HeckYeahTV app targets and uploads them to App Store Connect.

Options:
  -v, --version <build-version>
                   Build version (CFBundleVersion) applied to every target built.
                   Format: yyyyMMdd.N  e.g. $(date +%Y%m%d).1
                   Increment N for each build on the same date.
  -t, --targets <targets>
                   Comma delimited list of targets to build: iOS, tvOS, macOS
                   e.g. iOS,tvOS,macOS
  --no-upload      Archive and export locally only (no upload). Useful for testing.
  -h, --help       Show this help and exit.

Authentication:
  By default the upload uses the Apple ID account signed in to Xcode (Settings > Accounts).
  To use an App Store Connect API key instead, set all three environment variables:
    ASC_KEY_ID, ASC_ISSUER_ID, ASC_KEY_PATH (path to the AuthKey_XXXX.p8 file)

Output:
  Archives: ~/Library/Developer/Xcode/Archives/<date>/ (visible in Xcode's Organizer)
  Exports and logs: ~/Library/Developer/Xcode/AppStoreExports/<build-version>/

Examples:
  $(basename "${BASH_SOURCE[0]}") -v $(date +%Y%m%d).1 -t iOS,tvOS,macOS
  $(basename "${BASH_SOURCE[0]}") -v $(date +%Y%m%d).2 -t tvOS --no-upload
EOF
}

# Prints an error to stderr and exits with status 1.
fail() {
    echo "❌ $*" >&2
    exit 1
}

# MARK: - Help

# Help takes precedence over every other argument: print usage and do nothing else.
# This is a separate pre-scan (rather than a case in the parser below) so that help still
# works when it follows an invalid argument (`--bogus --help`) or a flag that expects a
# value (`-v --help`, which the parser would otherwise read as the version).
for arg in "$@"; do
    if [[ "${arg}" == "-h" || "${arg}" == "--help" ]]; then
        usage
        exit 0
    fi
done

# MARK: - Argument parsing
#
# To add an option: add a case here, a line in usage(), and a row in the README options table.

while [[ $# -gt 0 ]]; do
    case "$1" in
        -v|--version)
            [[ $# -ge 2 ]] || fail "Missing value for $1"
            BUILD_VERSION="$2"; shift 2 ;;
        -t|--targets)
            [[ $# -ge 2 ]] || fail "Missing value for $1"
            TARGETS_ARG="$2"; shift 2 ;;
        --no-upload)
            UPLOAD=false; shift ;;
        *)
            usage; fail "Unknown argument: $1" ;;
    esac
done

[[ -n "${BUILD_VERSION}" ]] || { usage; fail "A build version is required (-v yyyyMMdd.N)."; }
[[ -n "${TARGETS_ARG}" ]] || { usage; fail "At least one target is required (-t iOS,tvOS,macOS)."; }

# MARK: - Build version validation

# Must be yyyyMMdd.N where N is a positive integer with no leading zero.
# App Store Connect compares CFBundleVersion numerically, component by component, and each
# upload for a given marketing version (MARKETING_VERSION, e.g. 1.0.0) must be higher than
# the last. A leading zero (e.g. .01) would read as 1 and collide with .1, so it is rejected.
# BASH_REMATCH[1] holds the first capture group (the date).
if [[ ! "${BUILD_VERSION}" =~ ^([0-9]{8})\.([1-9][0-9]*)$ ]]; then
    fail "Invalid build version '${BUILD_VERSION}'. Expected yyyyMMdd.N, e.g. $(date +%Y%m%d).1"
fi
VERSION_DATE="${BASH_REMATCH[1]}"

# Ensure the date portion is a real calendar date. macOS (BSD) `date -j -f` parses without
# setting the clock. An out-of-range month (20261305) makes it fail, but an impossible day
# rolls forward (20260230 → 20260302), so we format it back and compare. If it fails or
# changes, the date was not real.
# Note: this uses BSD date syntax and will not work with GNU date (Linux/coreutils).
PARSED_DATE="$(date -j -f "%Y%m%d" "${VERSION_DATE}" "+%Y%m%d" 2>/dev/null || true)"
[[ "${PARSED_DATE}" == "${VERSION_DATE}" ]] || fail "Build version date '${VERSION_DATE}' is not a valid date."

# A date other than today is only a warning: re-running a failed upload just after
# midnight, for example, legitimately uses yesterday's date.
TODAY="$(date +%Y%m%d)"
if [[ "${VERSION_DATE}" != "${TODAY}" ]]; then
    echo "⚠️  Build version date ${VERSION_DATE} is not today (${TODAY})."
fi

# MARK: - Target validation
#
# Turns the user's "-t ios, tvOS,ios" into the canonical, de-duplicated list
# ("iOS" "tvOS"), preserving the order given. Platforms are built in that order.
# Lowercasing goes through `tr` because bash 3.2 has no ${var,,}.

SELECTED_TARGETS=()
IFS=',' read -r -a RAW_TARGETS <<< "${TARGETS_ARG}"
for raw in "${RAW_TARGETS[@]}"; do
    # Trim whitespace and match case-insensitively against the valid names.
    trimmed="$(echo "${raw}" | xargs)"
    [[ -n "${trimmed}" ]] || continue
    match=""
    for valid in "${VALID_TARGETS[@]}"; do
        if [[ "$(echo "${trimmed}" | tr '[:upper:]' '[:lower:]')" == "$(echo "${valid}" | tr '[:upper:]' '[:lower:]')" ]]; then
            match="${valid}"
        fi
    done
    [[ -n "${match}" ]] || fail "Unknown target '${trimmed}'. Valid targets: ${VALID_TARGETS[*]}"
    # Skip duplicates. Pads with spaces so "iOS" doesn't match inside a longer name.
    if [[ ! " ${SELECTED_TARGETS[*]-} " == *" ${match} "* ]]; then
        SELECTED_TARGETS+=("${match}")
    fi
done
[[ ${#SELECTED_TARGETS[@]} -gt 0 ]] || fail "No valid targets supplied."

# MARK: - Authentication
#
# With no ASC_* variables set, AUTH_ARGS stays empty and xcodebuild uses the Apple ID
# signed in to Xcode > Settings > Accounts (this is how the first uploads were done).
# Setting all three ASC_* variables switches to an App Store Connect API key, which is
# what you'd want for CI or a machine with no Xcode account. Setting only some of them is
# treated as a mistake rather than silently falling back to the Xcode account.

AUTH_ARGS=()
if [[ -n "${ASC_KEY_ID:-}" || -n "${ASC_ISSUER_ID:-}" || -n "${ASC_KEY_PATH:-}" ]]; then
    [[ -n "${ASC_KEY_ID:-}" && -n "${ASC_ISSUER_ID:-}" && -n "${ASC_KEY_PATH:-}" ]] \
        || fail "ASC_KEY_ID, ASC_ISSUER_ID and ASC_KEY_PATH must all be set to use an API key."
    [[ -f "${ASC_KEY_PATH}" ]] || fail "API key file not found: ${ASC_KEY_PATH}"
    AUTH_ARGS=(-authenticationKeyPath "${ASC_KEY_PATH}"
               -authenticationKeyID "${ASC_KEY_ID}"
               -authenticationKeyIssuerID "${ASC_ISSUER_ID}")
fi

# MARK: - Paths
#
# Output deliberately goes outside the repo: the project lives in iCloud Drive, and
# archives/IPAs are hundreds of MB that would otherwise sync to iCloud.
#   ARCHIVE_DIR matches where Xcode itself puts archives, so they appear in Organizer
#               (Window > Organizer), where they can be re-uploaded or inspected by hand.
#   OUTPUT_DIR  holds ExportOptions.plist, per-platform logs, and exported packages.
#               Re-running the same build version reuses (overwrites) this folder.

ARCHIVE_DIR="${HOME}/Library/Developer/Xcode/Archives/$(date +%Y-%m-%d)"
OUTPUT_DIR="${HOME}/Library/Developer/Xcode/AppStoreExports/${BUILD_VERSION}"
mkdir -p "${ARCHIVE_DIR}" "${OUTPUT_DIR}"

# The commit is printed so you can match an App Store Connect build back to source.
# Uncommitted changes are a warning, not an error, but such a build can't be reproduced.
GIT_COMMIT="$(git -C "${PROJECT_ROOT}" rev-parse --short HEAD 2>/dev/null || echo "unknown")"
if [[ -n "$(git -C "${PROJECT_ROOT}" status --porcelain 2>/dev/null)" ]]; then
    echo "⚠️  Working tree has uncommitted changes."
fi

echo "========================================"
echo " HeckYeahTV → App Store Connect"
echo "  Build version : ${BUILD_VERSION}"
echo "  Targets       : ${SELECTED_TARGETS[*]}"
echo "  Upload        : ${UPLOAD}"
echo "  Commit        : ${GIT_COMMIT}"
echo "  Auth          : $([[ ${#AUTH_ARGS[@]} -gt 0 ]] && echo "API key ${ASC_KEY_ID}" || echo "Xcode account")"
echo "  Output        : ${OUTPUT_DIR}"
echo "========================================"

# MARK: - Export options
#
# ExportOptions.plist tells `xcodebuild -exportArchive` how to sign and where to send the build.
# It is generated fresh on each run (one file shared by all platforms) rather than checked in,
# so the upload/no-upload choice and team ID always match this run. Keys
# (see `xcodebuild -help` for the full list):
#   method          app-store-connect: App Store / TestFlight distribution. This replaced
#                   the older "app-store" value in Xcode 15.3.
#   destination     upload: sign and send to App Store Connect.
#                   export: sign and write the .ipa/.pkg locally (--no-upload).
#   signingStyle    automatic: Xcode picks or creates the Apple Distribution certificate
#                   and App Store profiles. Together with -allowProvisioningUpdates, this
#                   means no certificates or profiles have to be managed by hand.
#   uploadSymbols   Sends dSYMs so App Store Connect crash reports are symbolicated.
#   manageAppVersionAndBuildNumber
#                   MUST stay false. If true, Xcode may silently replace our build number
#                   with its own, which defeats the yyyyMMdd.N scheme.

EXPORT_OPTIONS="${OUTPUT_DIR}/ExportOptions.plist"
DESTINATION="export"
${UPLOAD} && DESTINATION="upload"
cat > "${EXPORT_OPTIONS}" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>method</key>
    <string>app-store-connect</string>
    <key>destination</key>
    <string>${DESTINATION}</string>
    <key>teamID</key>
    <string>${TEAM_ID}</string>
    <key>signingStyle</key>
    <string>automatic</string>
    <key>uploadSymbols</key>
    <true/>
    <key>manageAppVersionAndBuildNumber</key>
    <false/>
</dict>
</plist>
EOF

# MARK: - Archive and export / upload
#
# For each platform: archive → check the build number → export (and upload).
# A failure in one platform is recorded and the loop moves on, so one broken platform
# doesn't block the others. The exit status at the end reflects any failures.
# xcodebuild output goes to per-platform log files (it is very noisy). On failure, the
# last 30 lines are echoed to the terminal, and the full log path is always printed.

SUCCEEDED=()
FAILED=()

for target in "${SELECTED_TARGETS[@]}"; do
    scheme="${target}_HeckYeahTV"
    archive_path="${ARCHIVE_DIR}/HeckYeahTV_${target}_${BUILD_VERSION}.xcarchive"
    export_path="${OUTPUT_DIR}/${target}"
    archive_log="${OUTPUT_DIR}/${target}-archive.log"
    export_log="${OUTPUT_DIR}/${target}-export.log"

    echo ""
    echo "▶︎ [${target}] Archiving ${scheme} (${BUILD_VERSION})…"
    echo "   log: ${archive_log}"

    # CURRENT_PROJECT_VERSION is overridden on the command line so the project file is never
    # modified. The app targets use generated Info.plists (no CFBundleVersion in the plist
    # files), so CFBundleVersion comes from this setting. Command-line build settings apply
    # to every target in the build, including Swift packages. That's harmless here.
    #
    # -allowProvisioningUpdates lets xcodebuild create or download certificates and profiles
    # through the Xcode account (or API key), the same as clicking through Xcode's dialogs.
    #
    # ${AUTH_ARGS[@]+"${AUTH_ARGS[@]}"} expands to nothing when AUTH_ARGS is empty (the bash 3.2
    # workaround described at the top of the file).
    if ! xcodebuild archive \
            -project "${PROJECT_PATH}" \
            -scheme "${scheme}" \
            -configuration "${CONFIGURATION}" \
            -destination "generic/platform=${target}" \
            -archivePath "${archive_path}" \
            -allowProvisioningUpdates \
            ${AUTH_ARGS[@]+"${AUTH_ARGS[@]}"} \
            CURRENT_PROJECT_VERSION="${BUILD_VERSION}" \
            > "${archive_log}" 2>&1; then
        echo "❌ [${target}] Archive failed. Last lines of log:"
        tail -n 30 "${archive_log}"
        FAILED+=("${target}")
        continue
    fi

    # Verify the archived app carries the requested build version before anything leaves the
    # machine. This catches a target that hard-codes CFBundleVersion in its Info.plist, or a
    # setting that overrides CURRENT_PROJECT_VERSION. The find covers both layouts:
    # iOS/tvOS (X.app/Info.plist) and macOS (X.app/Contents/Info.plist).
    app_plist="$(find "${archive_path}/Products/Applications" -maxdepth 3 -name Info.plist -path "*.app/*" | head -n 1)"
    archived_version="$(/usr/libexec/PlistBuddy -c "Print :CFBundleVersion" "${app_plist}" 2>/dev/null || true)"
    if [[ "${archived_version}" != "${BUILD_VERSION}" ]]; then
        echo "❌ [${target}] Archived CFBundleVersion is '${archived_version}', expected '${BUILD_VERSION}'."
        FAILED+=("${target}")
        continue
    fi
    echo "✅ [${target}] Archived: ${archive_path}"

    if ${UPLOAD}; then
        echo "▶︎ [${target}] Uploading to App Store Connect…"
    else
        echo "▶︎ [${target}] Exporting (no upload)…"
    fi
    echo "   log: ${export_log}"

    # Wrapped in a function so the retry below runs the identical command. Appends (>>) so
    # the log keeps both attempts. (bash functions are global, so redefining it on each loop
    # pass simply picks up the current platform's paths.)
    export_archive() {
        xcodebuild -exportArchive \
            -archivePath "${archive_path}" \
            -exportOptionsPlist "${EXPORT_OPTIONS}" \
            -exportPath "${export_path}" \
            -allowProvisioningUpdates \
            ${AUTH_ARGS[@]+"${AUTH_ARGS[@]}"} \
            >> "${export_log}" 2>&1
    }

    # Retry once: macOS packaging (productbuild) has been seen to fail transiently and succeed
    # on a second attempt (first deploy, 2026-12-05: it hung for exactly 10 minutes, then
    # reported "not a valid bundle component"). See README > Troubleshooting.
    # Retrying is safe: if the first attempt did upload, the retry fails with a "duplicate
    # build" error rather than creating a second build.
    # `: >` truncates the log so it holds only this run's attempts.
    : > "${export_log}"
    if ! export_archive; then
        echo "⚠️  [${target}] Export/upload failed, retrying once…"
        export_archive || export_failed=true
    fi
    if [[ "${export_failed:-false}" == true ]]; then
        unset export_failed
        echo "❌ [${target}] Export/upload failed. Last lines of log:"
        tail -n 30 "${export_log}"
        FAILED+=("${target}")
        continue
    fi

    if ${UPLOAD}; then
        echo "✅ [${target}] Uploaded ${BUILD_VERSION}"
    else
        echo "✅ [${target}] Exported: ${export_path}"
    fi
    SUCCEEDED+=("${target}")
done

# MARK: - Summary
#
# ${ARR[*]-none} prints "none" for an empty array (bash 3.2 safe). Exits 1 if any platform
# failed so callers (CI, other scripts) can detect partial failure.

echo ""
echo "========================================"
echo " Summary for ${BUILD_VERSION}"
echo "  Succeeded : ${SUCCEEDED[*]-none}"
echo "  Failed    : ${FAILED[*]-none}"
echo "========================================"

[[ ${#FAILED[@]} -eq 0 ]] || exit 1
