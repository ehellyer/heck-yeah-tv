#!/usr/bin/env bash
#
# deploy_to_appstoreconnect.sh
#
# Archives the selected HeckYeahTV app targets and uploads them to App Store Connect.
# Designed to run unattended: locked screen, SSH session, no keyboard or display.
# Run with -h or --help for usage.
#
# Maintainer notes live in build_scripts/README.md (how it works, design decisions,
# headless setup, troubleshooting). Read that before changing this file.
#
# Compatibility: this must run on the bash that ships with macOS (3.2). That rules out
# associative arrays, ${var,,} lowercasing, mapfile, etc. It also means empty arrays
# must be expanded as ${ARR[@]+"${ARR[@]}"} or ${ARR[*]-default}, because under
# `set -u` bash 3.2 treats "${ARR[@]}" on an empty array as an unbound variable.
#
# Tools are called by absolute path where Homebrew ships a different version
# (/usr/bin/openssl is LibreSSL; Homebrew's openssl may not be on PATH in an SSH session).
#

# -e: stop on any unhandled error, -u: error on unset variables, -o pipefail: a pipeline
# fails if any command in it fails. xcodebuild failures are handled explicitly below
# (inside `if !`), so one platform failing does not abort the remaining platforms.
set -euo pipefail

# Kept for the logging re-run (see "Logging"); argument parsing consumes "$@".
ORIGINAL_ARGS=("$@")

# MARK: - Configuration
#
# Everything project-specific lives here. If the project, team or schemes change, this is
# the first (and usually only) place to edit.

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
PROJECT_PATH="${PROJECT_ROOT}/HeckYeahTV.xcodeproj"
CONFIGURATION="Release"
TEAM_ID="84CS8BE5EQ"
# Used by the preflight to confirm the API key can see the app in App Store Connect.
BUNDLE_ID="com.hellyermedia.heckyeahtv.app"

# Each entry is used in three ways, so the names must match exactly:
#   1. What the user types after -t (matched case-insensitively).
#   2. The scheme name: "<target>_HeckYeahTV" (e.g. tvOS_HeckYeahTV).
#   3. The xcodebuild destination: "generic/platform=<target>" (iOS, tvOS, macOS are
#      the names xcodebuild expects).
VALID_TARGETS=("iOS" "tvOS" "macOS")

# Secrets (API key details, build keychain password) are read from this file. It lives
# outside the repo and outside iCloud Drive, and must be chmod 600. Created by
# setup_headless_deploy.sh. Override the location with HYTV_DEPLOY_ENV_FILE.
DEPLOY_ENV_FILE="${HYTV_DEPLOY_ENV_FILE:-${HOME}/.appstoreconnect/heckyeahtv.env}"

# The only keys the env file may set. Anything else is rejected as a typo.
ENV_FILE_KEYS=" ASC_KEY_ID ASC_ISSUER_ID ASC_KEY_PATH BUILD_KEYCHAIN_PATH BUILD_KEYCHAIN_PASSWORD "

EXPORTS_ROOT="${HOME}/Library/Developer/Xcode/AppStoreExports"

# Preflight thresholds.
# A three-platform run writes ~400 MB of archives plus a few GB of DerivedData intermediates.
MIN_FREE_GB=5                   # Below this the run is stopped.
WARN_FREE_GB=20                 # Below this the preflight warns.
CERT_EXPIRY_WARN_DAYS=30        # Warn this many days before the signing certificate expires.
KEYCHAIN_PROMPT_TIMEOUT=30      # Seconds before a test signature is assumed to be stuck on a prompt.

# Values filled in by argument parsing.
BUILD_VERSION=""
TARGETS_ARG=""
UPLOAD=true
PREFLIGHT_ONLY=false

# MARK: - Helpers

# Prints the help text. Keep this in sync with the options handled in "Argument parsing"
# and with build_scripts/README.md. $(date ...) makes the examples show today's version.
usage() {
    cat <<EOF
Usage: $(basename "${BASH_SOURCE[0]}") -v <build-version> -t <targets> [--no-upload]
       $(basename "${BASH_SOURCE[0]}") --preflight
       $(basename "${BASH_SOURCE[0]}") -h | --help

Archives the selected HeckYeahTV app targets and uploads them to App Store Connect.
Runs unattended (locked screen, SSH, no display) once headless setup is done.

Options:
  -v, --version <build-version>
                   Build version (CFBundleVersion) applied to every target built.
                   Format: yyyyMMdd.N  e.g. $(date +%Y%m%d).1
                   Increment N for each build on the same date.
  -t, --targets <targets>
                   Comma delimited list of targets to build: iOS, tvOS, macOS
                   e.g. iOS,tvOS,macOS
  --no-upload      Archive and export locally only (no upload). Useful for testing.
  --preflight      Only run the environment checks (auth, signing, disk, network) and
                   exit. Takes a few seconds. Every build runs these checks first anyway.
  -h, --help       Show this help and exit.

Authentication and signing (read from ${DEPLOY_ENV_FILE}
or from environment variables, which take priority):
  ASC_KEY_ID, ASC_ISSUER_ID, ASC_KEY_PATH
                   App Store Connect API key. Required for unattended runs.
                   Without it, the Apple ID in Xcode > Settings > Accounts is used,
                   which fails when the screen is locked or there is no GUI session.
  BUILD_KEYCHAIN_PATH, BUILD_KEYCHAIN_PASSWORD
                   Dedicated keychain holding the Apple Development identity, unlocked
                   by the script. Required for SSH / no-login sessions.
  Set these up once with: build_scripts/setup_headless_deploy.sh --help

Output:
  Archives: ~/Library/Developer/Xcode/Archives/<date>/ (visible in Xcode's Organizer)
  Exports and logs: ~/Library/Developer/Xcode/AppStoreExports/<build-version>/
    run.log      everything this script printed, with timestamps
    result.txt   one-line-per-platform outcome, for scripts and quick checks

Examples:
  $(basename "${BASH_SOURCE[0]}") --preflight
  $(basename "${BASH_SOURCE[0]}") -v $(date +%Y%m%d).1 -t iOS,tvOS,macOS
  $(basename "${BASH_SOURCE[0]}") -v $(date +%Y%m%d).2 -t tvOS --no-upload
EOF
}

# Timestamped output. Everything goes through these so run.log reads as a timeline.
log() {
    echo "[$(date '+%H:%M:%S')] $*"
}

# Prints an error to stderr and exits with status 1.
fail() {
    echo "[$(date '+%H:%M:%S')] ❌ $*" >&2
    exit 1
}

# Runs a command and kills it after $1 seconds. macOS has no `timeout` command; perl's
# alarm survives exec, so the command itself receives SIGALRM. A timed-out command exits
# with status 142 (128 + SIGALRM). Used wherever a hidden keychain prompt could otherwise
# hang an unattended run forever.
with_timeout() {
    local seconds="$1"
    shift
    /usr/bin/perl -e 'alarm shift; exec @ARGV or die "exec failed: $!\n"' "${seconds}" "$@"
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
        --preflight)
            PREFLIGHT_ONLY=true; shift ;;
        *)
            usage; fail "Unknown argument: $1" ;;
    esac
done

if ! ${PREFLIGHT_ONLY}; then
    [[ -n "${BUILD_VERSION}" ]] || { usage; fail "A build version is required (-v yyyyMMdd.N)."; }
    [[ -n "${TARGETS_ARG}" ]] || { usage; fail "At least one target is required (-t iOS,tvOS,macOS)."; }
fi

# MARK: - Build version validation

if ! ${PREFLIGHT_ONLY}; then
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
fi

# MARK: - Target validation
#
# Turns the user's "-t ios, tvOS,ios" into the canonical, de-duplicated list
# ("iOS" "tvOS"), preserving the order given. Platforms are built in that order.
# Lowercasing goes through `tr` because bash 3.2 has no ${var,,}.

SELECTED_TARGETS=()
if ! ${PREFLIGHT_ONLY}; then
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
fi

# MARK: - Secrets file
#
# The env file is parsed, not sourced, so it can't run code: only KEY=value lines with keys
# from ENV_FILE_KEYS are accepted. Values may be wrapped in single or double quotes, and a
# leading ~/ is expanded. A variable already set in the environment wins over the file, so
# a one-off run can override a value without editing the file. Values are never printed.

ENV_FILE_STATUS="not found (${DEPLOY_ENV_FILE})"
if [[ -f "${DEPLOY_ENV_FILE}" ]]; then
    env_owner="$(stat -f '%Su' "${DEPLOY_ENV_FILE}")"
    env_perms="$(stat -f '%Lp' "${DEPLOY_ENV_FILE}")"
    [[ "${env_owner}" == "$(id -un)" ]] \
        || fail "${DEPLOY_ENV_FILE} is owned by ${env_owner}, not $(id -un). Refusing to read secrets from it."
    [[ "${env_perms}" == "600" || "${env_perms}" == "400" ]] \
        || fail "${DEPLOY_ENV_FILE} has permissions ${env_perms}. It holds secrets; run: chmod 600 \"${DEPLOY_ENV_FILE}\""

    # Regexes live in variables: bash 3.2 treats quotes inside a literal =~ pattern differently
    # from later versions, and variables behave the same everywhere.
    re_skip='^[[:space:]]*(#.*)?$'
    re_assign='^[[:space:]]*(export[[:space:]]+)?([A-Z_][A-Z0-9_]*)=(.*)$'
    re_double_quoted='^"(.*)"$'
    re_single_quoted="^'(.*)'\$"
    line_number=0
    while IFS= read -r line || [[ -n "${line}" ]]; do
        line_number=$((line_number + 1))
        [[ "${line}" =~ ${re_skip} ]] && continue
        # The line itself is not echoed in errors because it may contain a password.
        [[ "${line}" =~ ${re_assign} ]] || fail "${DEPLOY_ENV_FILE} line ${line_number}: expected KEY=value."
        key="${BASH_REMATCH[2]}"
        value="${BASH_REMATCH[3]}"
        [[ "${ENV_FILE_KEYS}" == *" ${key} "* ]] \
            || fail "${DEPLOY_ENV_FILE} line ${line_number}: unknown key '${key}'. Allowed:${ENV_FILE_KEYS}"
        if [[ "${value}" =~ ${re_double_quoted} || "${value}" =~ ${re_single_quoted} ]]; then
            value="${BASH_REMATCH[1]}"
        fi
        if [[ "${value}" == "~/"* ]]; then
            value="${HOME}/${value#\~/}"
        fi
        if [[ -z "${!key:-}" ]]; then
            export "${key}=${value}"
        fi
    done < "${DEPLOY_ENV_FILE}"
    ENV_FILE_STATUS="loaded (${DEPLOY_ENV_FILE})"
fi

# MARK: - Authentication
#
# With an API key (all three ASC_* set), xcodebuild authenticates with a JSON Web Token
# signed by the .p8 file. Nothing touches the keychain, so it works with a locked screen,
# over SSH, and with no Xcode account signed in. This is the supported unattended mode.
#
# With no ASC_* variables, AUTH_ARGS stays empty and xcodebuild uses the Apple ID signed in
# to Xcode > Settings > Accounts. Its token lives in the login keychain and can only be read
# while the screen is unlocked; with a locked screen the upload fails with -25308 "User
# interaction is not allowed" (2026-12-25). The preflight warns about this mode.
#
# Setting only some of the ASC_* variables is treated as a mistake rather than silently
# falling back to the Xcode account.

AUTH_MODE="xcode-account"
AUTH_ARGS=()
if [[ -n "${ASC_KEY_ID:-}" || -n "${ASC_ISSUER_ID:-}" || -n "${ASC_KEY_PATH:-}" ]]; then
    [[ -n "${ASC_KEY_ID:-}" && -n "${ASC_ISSUER_ID:-}" && -n "${ASC_KEY_PATH:-}" ]] \
        || fail "ASC_KEY_ID, ASC_ISSUER_ID and ASC_KEY_PATH must all be set to use an API key."
    [[ -f "${ASC_KEY_PATH}" ]] || fail "API key file not found: ${ASC_KEY_PATH}"
    AUTH_MODE="api-key"
    AUTH_ARGS=(-authenticationKeyPath "${ASC_KEY_PATH}"
               -authenticationKeyID "${ASC_KEY_ID}"
               -authenticationKeyIssuerID "${ASC_ISSUER_ID}")
fi

# MARK: - Signing keychain
#
# Archiving signs the app with the Apple Development identity (export then re-signs it for
# distribution using Apple's cloud-managed certificate, which needs no local key).
#
# The login keychain is only unlocked while you are logged in at the Mac. In an SSH session
# or after a reboot with nobody logged in, codesign can't use its key and the archive fails
# with errSecInternalComponent. A dedicated build keychain fixes that: the script unlocks it
# with its own password, and setup_headless_deploy.sh sets the key's partition list so
# codesign may use it without a prompt.
#
# OTHER_CODE_SIGN_FLAGS points codesign at the build keychain explicitly, so it never picks
# a copy of the same identity in a locked login keychain. (The build keychain path must not
# contain spaces, because build settings split on them. The default path has none.)

SIGN_MODE="login-keychain"
SIGN_ARGS=()
if [[ -n "${BUILD_KEYCHAIN_PATH:-}" || -n "${BUILD_KEYCHAIN_PASSWORD:-}" ]]; then
    [[ -n "${BUILD_KEYCHAIN_PATH:-}" && -n "${BUILD_KEYCHAIN_PASSWORD:-}" ]] \
        || fail "BUILD_KEYCHAIN_PATH and BUILD_KEYCHAIN_PASSWORD must both be set to use a build keychain."
    [[ -f "${BUILD_KEYCHAIN_PATH}" ]] || fail "Build keychain not found: ${BUILD_KEYCHAIN_PATH}"
    [[ "${BUILD_KEYCHAIN_PATH}" != *" "* ]] || fail "Build keychain path must not contain spaces: ${BUILD_KEYCHAIN_PATH}"
    SIGN_MODE="build-keychain"
    SIGN_ARGS=("OTHER_CODE_SIGN_FLAGS=--keychain ${BUILD_KEYCHAIN_PATH}")
fi

# Unlocks the build keychain and turns off its auto-lock (no timeout, no lock on sleep), so
# it stays usable for the whole run. Safe to call repeatedly. No-op with the login keychain.
# Note: the password is briefly visible to `ps` as a security(1) argument. It only protects
# the build keychain, which holds nothing but the development signing identity.
unlock_build_keychain() {
    [[ "${SIGN_MODE}" == "build-keychain" ]] || return 0
    security unlock-keychain -p "${BUILD_KEYCHAIN_PASSWORD}" "${BUILD_KEYCHAIN_PATH}" \
        && security set-keychain-settings "${BUILD_KEYCHAIN_PATH}"
}

# MARK: - Logging
#
# Output deliberately goes outside the repo: the project lives in iCloud Drive, and
# archives/IPAs are hundreds of MB that would otherwise sync to iCloud.
#   ARCHIVE_DIR matches where Xcode itself puts archives, so they appear in Organizer
#               (Window > Organizer), where they can be re-uploaded or inspected by hand.
#   OUTPUT_DIR  holds ExportOptions.plist, logs, copies of Apple's distribution logs, and
#               exported packages. Re-running the same build version reuses this folder.
#
# All script output is copied to run.log (or a timestamped preflight log), so an unattended
# run leaves a complete record even if the terminal is gone.
#
# How: the first invocation picks the log path, then re-runs this script with the same
# arguments piped through tee, waits for it, and exits with its status. HYTV_RUN_LOG marks
# the inner run. (A simpler `exec > >(tee …)` lets the script exit before tee has finished
# writing, so the tail of the output could be missing or print after the shell prompt.)
# Note: everything above this point runs twice, which is fine because it has no side effects.

RUN_STARTED_AT="$(date +%s)"
if ! ${PREFLIGHT_ONLY}; then
    ARCHIVE_DIR="${HOME}/Library/Developer/Xcode/Archives/$(date +%Y-%m-%d)"
    OUTPUT_DIR="${EXPORTS_ROOT}/${BUILD_VERSION}"
    RESULT_FILE="${OUTPUT_DIR}/result.txt"
fi
if [[ -z "${HYTV_RUN_LOG:-}" ]]; then
    if ${PREFLIGHT_ONLY}; then
        mkdir -p "${EXPORTS_ROOT}"
        HYTV_RUN_LOG="${EXPORTS_ROOT}/preflight-$(date +%Y%m%d-%H%M%S).log"
    else
        mkdir -p "${ARCHIVE_DIR}" "${OUTPUT_DIR}"
        HYTV_RUN_LOG="${OUTPUT_DIR}/run.log"
        rm -f "${RESULT_FILE}"
    fi
    : > "${HYTV_RUN_LOG}"
    export HYTV_RUN_LOG
    # set +e so a failing inner run doesn't stop this one before its exit status is read.
    set +e
    "${BASH}" "${BASH_SOURCE[0]}" ${ORIGINAL_ARGS[@]+"${ORIGINAL_ARGS[@]}"} 2>&1 | tee -a "${HYTV_RUN_LOG}"
    inner_status="${PIPESTATUS[0]}"
    exit "${inner_status}"
fi
RUN_LOG="${HYTV_RUN_LOG}"

# Keep the Mac awake for as long as this script runs. -i prevents idle sleep and -s prevents
# system sleep on AC power; the display may still sleep and the screen may lock, which is fine.
# -w ties caffeinate's lifetime to this process, so it exits on its own.
if ! ${PREFLIGHT_ONLY}; then
    /usr/bin/caffeinate -i -s -w $$ &
fi

# MARK: - Preflight
#
# Fast checks that catch every failure seen so far before spending 5+ minutes archiving.
# Each check prints ✅ (pass), ⚠️ (warning, run continues) or ❌ (error, run stops).
# To add a check: write a check_* function using pass/warn/bad, and call it from run_preflight.

PREFLIGHT_ERRORS=0
PREFLIGHT_WARNINGS=0
pass() { log "   ✅ $*"; }
warn() { log "   ⚠️  $*"; PREFLIGHT_WARNINGS=$((PREFLIGHT_WARNINGS + 1)); }
bad()  { log "   ❌ $*"; PREFLIGHT_ERRORS=$((PREFLIGHT_ERRORS + 1)); }
more() { log "      $*"; }   # Continuation line for the warn/bad above; not counted again.

check_session() {
    log "Session"
    local console_user
    console_user="$(stat -f '%Su' /dev/console 2>/dev/null || echo unknown)"
    if [[ -n "${SSH_CONNECTION:-}" ]]; then
        pass "SSH session (console user: ${console_user})"
    else
        pass "Local session (console user: ${console_user})"
    fi
    if pmset -g batt 2>/dev/null | head -n 1 | grep -q "AC Power"; then
        pass "On AC power (sleep is blocked for the duration of the run)"
    else
        warn "On battery power. caffeinate can only block idle sleep; plug in for long runs."
    fi
}

check_xcode() {
    log "Xcode"
    local version rc=0
    version="$(xcodebuild -version 2>/dev/null | tr '\n' ' ')" || rc=$?
    if [[ ${rc} -ne 0 || -z "${version}" ]]; then
        bad "xcodebuild not usable. Check: xcode-select -p"
        return
    fi
    pass "${version}($(xcode-select -p))"
    rc=0
    xcodebuild -checkFirstLaunchStatus >/dev/null 2>&1 || rc=$?
    if [[ ${rc} -eq 0 ]]; then
        pass "First-launch tasks and license complete"
    else
        bad "Xcode needs first-launch setup or license acceptance. Run: sudo xcodebuild -runFirstLaunch"
    fi
}

check_disk() {
    log "Disk"
    local free_kb free_gb
    free_kb="$(df -k "${HOME}" | awk 'NR == 2 { print $4 }')"
    free_gb=$((free_kb / 1024 / 1024))
    if [[ ${free_gb} -ge ${WARN_FREE_GB} ]]; then
        pass "${free_gb} GB free"
    elif [[ ${free_gb} -ge ${MIN_FREE_GB} ]]; then
        warn "Only ${free_gb} GB free. Old archives are in ~/Library/Developer/Xcode/Archives and build"
        more "products in ~/Library/Developer/Xcode/DerivedData; both are safe to delete."
    else
        bad "Only ${free_gb} GB free; need at least ${MIN_FREE_GB} GB. Old archives are in ~/Library/Developer/Xcode/Archives"
        more "and build products in ~/Library/Developer/Xcode/DerivedData; both are safe to delete."
    fi
}

# Base64url without padding, as JWT requires.
b64url() {
    /usr/bin/openssl base64 -A | tr '+/' '-_' | tr -d '='
}

# Left-pads a hex string to 64 characters (32 bytes).
pad_hex64() {
    local hex="$1"
    while [[ ${#hex} -lt 64 ]]; do hex="0${hex}"; done
    echo "${hex:$((${#hex} - 64))}"
}

# Builds a short-lived App Store Connect API token (ES256 JWT), the same kind of token
# xcodebuild creates from the .p8 file. openssl produces a DER-encoded ECDSA signature
# (SEQUENCE of two INTEGERs r and s); JWT needs the raw 64-byte r||s, so the integers are
# extracted with asn1parse and padded to 32 bytes each.
make_asc_token() {
    local now header payload signing_input integers r s signature
    now="$(date +%s)"
    header="$(printf '{"alg":"ES256","kid":"%s","typ":"JWT"}' "${ASC_KEY_ID}" | b64url)"
    payload="$(printf '{"iss":"%s","iat":%d,"exp":%d,"aud":"appstoreconnect-v1"}' \
        "${ASC_ISSUER_ID}" "${now}" "$((now + 600))" | b64url)"
    signing_input="${header}.${payload}"
    integers="$(printf '%s' "${signing_input}" \
        | /usr/bin/openssl dgst -sha256 -sign "${ASC_KEY_PATH}" \
        | /usr/bin/openssl asn1parse -inform DER \
        | awk -F: '/INTEGER/ { print $NF }')"
    r="$(pad_hex64 "$(echo "${integers}" | sed -n 1p)")"
    s="$(pad_hex64 "$(echo "${integers}" | sed -n 2p)")"
    signature="$(printf '%s%s' "${r}" "${s}" | xxd -r -p | b64url)"
    echo "${signing_input}.${signature}"
}

check_auth() {
    log "App Store Connect authentication"
    if [[ "${AUTH_MODE}" != "api-key" ]]; then
        warn "No API key configured; using the Xcode account (Settings > Accounts)."
        more "That only works while you are logged in with the screen unlocked. A locked screen"
        more "makes the upload fail with -25308. Run build_scripts/setup_headless_deploy.sh."
        return
    fi
    pass "API key ${ASC_KEY_ID} (issuer ${ASC_ISSUER_ID})"

    local perms
    perms="$(stat -f '%Lp' "${ASC_KEY_PATH}")"
    if [[ "${perms}" == "600" || "${perms}" == "400" ]]; then
        pass "Key file ${ASC_KEY_PATH} (permissions ${perms})"
    else
        warn "Key file ${ASC_KEY_PATH} has permissions ${perms}; run: chmod 600 \"${ASC_KEY_PATH}\""
    fi
    if ! /usr/bin/openssl pkey -in "${ASC_KEY_PATH}" -noout >/dev/null 2>&1; then
        bad "Key file is not a readable private key. Download a new .p8 from App Store Connect."
        return
    fi

    # A real API call proves the key, key ID and issuer ID all match, the key hasn't been
    # revoked, the clock is right, the network works, and the key can see this app.
    local token response_file http_code rc=0
    token="$(make_asc_token)" || { bad "Could not sign an API token with the key file."; return; }
    response_file="$(mktemp)"
    http_code="$(curl -sS -g --max-time 30 -o "${response_file}" -w '%{http_code}' \
        -H "Authorization: Bearer ${token}" \
        "https://api.appstoreconnect.apple.com/v1/apps?filter[bundleId]=${BUNDLE_ID}&fields[apps]=bundleId" \
        2>&1)" || rc=$?
    if [[ ${rc} -ne 0 ]]; then
        bad "Could not reach api.appstoreconnect.apple.com (curl exit ${rc}: ${http_code}). Check the network."
    # The API pretty-prints its JSON ("bundleId" : "…"), so allow any whitespace around the colon.
    elif [[ "${http_code}" == "200" ]] && grep -qE "\"bundleId\"[[:space:]]*:[[:space:]]*\"${BUNDLE_ID//./\\.}\"" "${response_file}"; then
        pass "API key accepted by App Store Connect and can see ${BUNDLE_ID}"
    elif [[ "${http_code}" == "200" ]]; then
        bad "API key works but can't see ${BUNDLE_ID}. Is the key from team ${TEAM_ID}, with access to this app?"
    elif [[ "${http_code}" == "401" ]]; then
        bad "App Store Connect rejected the key (401). Check ASC_KEY_ID and ASC_ISSUER_ID match the .p8,"
        more "that the key hasn't been revoked, and that this Mac's clock is correct."
    elif [[ "${http_code}" == "403" ]]; then
        bad "API key lacks permission (403). Give it the Admin role in App Store Connect."
    else
        bad "Unexpected response from App Store Connect (HTTP ${http_code}). Body: $(head -c 300 "${response_file}")"
    fi
    rm -f "${response_file}"
}

check_signing() {
    log "Code signing (archive step)"
    local keychain_args=() codesign_keychain_args=()
    if [[ "${SIGN_MODE}" == "build-keychain" ]]; then
        if ! unlock_build_keychain >/dev/null 2>&1; then
            bad "Could not unlock ${BUILD_KEYCHAIN_PATH}. BUILD_KEYCHAIN_PASSWORD is wrong or the keychain is damaged."
            more "Re-run build_scripts/setup_headless_deploy.sh --p12 <identity.p12>."
            return
        fi
        pass "Build keychain unlocked: ${BUILD_KEYCHAIN_PATH}"
        if security list-keychains -d user | grep -q "${BUILD_KEYCHAIN_PATH}"; then
            pass "Build keychain is in the keychain search list"
        else
            bad "Build keychain is not in the keychain search list, so Xcode won't find the identity."
            more "Re-run build_scripts/setup_headless_deploy.sh --p12 <identity.p12>."
        fi
        keychain_args=("${BUILD_KEYCHAIN_PATH}")
        codesign_keychain_args=(--keychain "${BUILD_KEYCHAIN_PATH}")
    else
        warn "No build keychain configured; using the login keychain. That only works while you"
        more "are logged in at the Mac (fails over SSH). Run build_scripts/setup_headless_deploy.sh."
    fi

    local identity_line identity_hash identity_name
    identity_line="$(security find-identity -v -p codesigning ${keychain_args[@]+"${keychain_args[@]}"} 2>/dev/null \
        | grep '"Apple Development' | head -n 1 || true)"
    if [[ -z "${identity_line}" ]]; then
        bad "No valid Apple Development signing identity found."
        return
    fi
    identity_hash="$(echo "${identity_line}" | awk '{ print $2 }')"
    identity_name="$(echo "${identity_line}" | sed 's/^[^"]*"//; s/"$//')"
    pass "Identity: ${identity_name}"

    # Warn before the certificate expires. When Xcode renews it, the new one lands in the
    # login keychain only, so the build keychain needs re-importing.
    # Old, expired certificates keep the same name, so the certificate is picked by the
    # identity's SHA-1 hash: `-a -Z -p` prints every match as "SHA-1 hash: …" followed by its
    # PEM block, and awk keeps only the block after the matching hash.
    local end_date end_epoch days_left
    end_date="$(security find-certificate -a -Z -p -c "${identity_name}" ${keychain_args[@]+"${keychain_args[@]}"} 2>/dev/null \
        | awk -v hash="${identity_hash}" '
            /^SHA-1 hash:/ { keep = ($3 == hash) }
            keep && /-----BEGIN CERTIFICATE-----/ { printing = 1 }
            keep && printing { print }
            /-----END CERTIFICATE-----/ { if (printing) exit }' \
        | /usr/bin/openssl x509 -noout -enddate 2>/dev/null | sed 's/^notAfter=//' | tr -s ' ')"
    end_epoch="$(date -j -f '%b %d %H:%M:%S %Y %Z' "${end_date}" +%s 2>/dev/null || true)"
    if [[ -n "${end_epoch}" ]]; then
        days_left=$(( (end_epoch - $(date +%s)) / 86400 ))
        if [[ ${days_left} -le ${CERT_EXPIRY_WARN_DAYS} ]]; then
            warn "Certificate expires in ${days_left} days (${end_date}). Renew it in Xcode, then re-import with setup_headless_deploy.sh."
        else
            pass "Certificate valid for ${days_left} more days"
        fi
    else
        warn "Could not read the certificate's expiry date."
    fi

    # Sign a scratch file with the same identity and keychain the archive will use. If the key
    # can't be used without a prompt, codesign either fails at once (no GUI available) or
    # waits on an invisible dialog (locked screen); the timeout turns the wait into a failure.
    local scratch_dir output rc=0
    scratch_dir="$(mktemp -d)"
    cp /usr/bin/true "${scratch_dir}/signing-test"
    output="$(with_timeout "${KEYCHAIN_PROMPT_TIMEOUT}" codesign --force --sign "${identity_hash}" \
        ${codesign_keychain_args[@]+"${codesign_keychain_args[@]}"} "${scratch_dir}/signing-test" 2>&1)" || rc=$?
    rm -rf "${scratch_dir}"
    if [[ ${rc} -eq 0 ]]; then
        pass "Test signature succeeded without user interaction"
    elif [[ ${rc} -eq 142 ]]; then
        bad "Test signature hung for ${KEYCHAIN_PROMPT_TIMEOUT}s, waiting on a keychain prompt nobody can answer."
        more "Re-run build_scripts/setup_headless_deploy.sh to set the key's partition list."
    else
        bad "Test signature failed (exit ${rc}): ${output}"
        more "The signing key is locked or not usable without a prompt. See README > Troubleshooting."
    fi
}

check_network() {
    # With an API key, check_auth already made a real API call.
    [[ "${AUTH_MODE}" == "api-key" ]] && return 0
    log "Network"
    local rc=0
    curl -sS -o /dev/null --max-time 15 https://api.appstoreconnect.apple.com/ 2>/dev/null || rc=$?
    if [[ ${rc} -eq 0 ]]; then
        pass "api.appstoreconnect.apple.com reachable"
    else
        bad "Could not reach api.appstoreconnect.apple.com (curl exit ${rc})."
    fi
}

run_preflight() {
    log "Preflight checks"
    check_session
    check_xcode
    check_disk
    check_auth
    check_network
    check_signing
    if [[ ${PREFLIGHT_ERRORS} -gt 0 ]]; then
        log "❌ Preflight failed: ${PREFLIGHT_ERRORS} error(s), ${PREFLIGHT_WARNINGS} warning(s)."
        return 1
    fi
    if [[ ${PREFLIGHT_WARNINGS} -gt 0 ]]; then
        log "⚠️  Preflight passed with ${PREFLIGHT_WARNINGS} warning(s). This run may need you at the Mac."
    else
        log "✅ Preflight passed. Safe to run unattended."
    fi
}

# MARK: - Failure diagnosis
#
# xcodebuild's real error is often buried in hundreds of lines, and some messages are
# misleading (a keychain prompt that can't be shown is reported as "missing Xcode-Token").
# diagnose_log scans a log for known failure signatures and prints the likely cause and fix.
# To teach it a new failure: add a pattern + explanation below, and a row in the README table.

# True if the log shows a failure that retrying won't fix (auth, permissions, duplicates).
is_permanent_failure() {
    grep -qE "Failed to Use Accounts|No Accounts|No Account for Team|NOT_AUTHORIZED|Authentication credentials are missing or invalid|Cloud signing permission|ENTITY_ERROR\.ATTRIBUTE\.INVALID\.DUPLICATE|bundle version must be higher|has already been used|required agreement" "$1"
}

diagnose_log() {
    local log_file="$1" found=false
    hint() { log "   → $*"; found=true; }

    log "Diagnosis (${log_file##*/}):"
    if grep -q "User interaction is not allowed" "${log_file}"; then
        if [[ "${AUTH_MODE}" == "api-key" ]]; then
            hint "Keychain '-25308 User interaction is not allowed' lines appear, but this run uses an API key,"
            hint "so they are xcodebuild probing the Xcode account and are harmless. Look at the other hints."
        else
            hint "The Xcode account's token is in the login keychain, which can't be read while the screen is"
            hint "locked or without a GUI session (-25308). Configure an API key: setup_headless_deploy.sh."
        fi
    fi
    if grep -qE "Failed to Use Accounts|No Accounts|No Account for Team" "${log_file}"; then
        if [[ "${AUTH_MODE}" == "api-key" ]]; then
            hint "xcodebuild could not authenticate with the API key. Run --preflight to test the key."
        else
            hint "xcodebuild could not use the Xcode account. Sign in at Xcode > Settings > Accounts, or use an API key."
        fi
    fi
    if grep -qE "NOT_AUTHORIZED|Authentication credentials are missing or invalid|status code 401" "${log_file}"; then
        hint "App Store Connect rejected the credentials (401). Check the key IDs, or create a new key."
    fi
    if grep -qiE "Cloud signing permission|cloud-managed distribution certificate|does not have permission|status code 403" "${log_file}"; then
        hint "Permission denied. Cloud-managed distribution signing needs an API key with the Admin role."
    fi
    if grep -q "errSecInternalComponent" "${log_file}"; then
        hint "codesign could not use the private key (keychain locked or no prompt possible)."
        hint "Use the build keychain (setup_headless_deploy.sh), then run --preflight."
    fi
    if grep -qE "No signing certificate|No certificate for team|doesn't include signing certificate" "${log_file}"; then
        hint "The Apple Development certificate is missing or doesn't match the profile. If Xcode renewed it,"
        hint "re-export it and run: setup_headless_deploy.sh --p12 <identity.p12>."
    fi
    if grep -qE "No profiles for|requires a provisioning profile|Provisioning profile .* doesn't" "${log_file}"; then
        hint "Provisioning profile problem. -allowProvisioningUpdates should fix it; check the key's role is Admin."
    fi
    if grep -qE "ENTITY_ERROR\.ATTRIBUTE\.INVALID\.DUPLICATE|bundle version must be higher|has already been used" "${log_file}"; then
        hint "This build number was already uploaded for this platform. Re-run with the next N (-v yyyyMMdd.N+1)."
    fi
    if grep -qiE "required agreement|agreement .* (has|have) not been (signed|accepted)" "${log_file}"; then
        hint "An agreement needs accepting. Sign in to App Store Connect (or developer.apple.com) and accept it."
    fi
    if grep -qE "not a valid bundle component|productbuild failed" "${log_file}"; then
        hint "Transient macOS packaging failure (seen 2026-12-05). The script retried once. Re-run if it failed twice."
    fi
    if grep -qE "NSURLErrorDomain|The Internet connection appears to be offline|The request timed out|Could not resolve host" "${log_file}"; then
        hint "Network error talking to Apple. Check the connection and re-run."
    fi
    if ! ${found}; then
        log "   → No known failure pattern matched. Read the full log, and for exports the copied"
        log "     distribution logs (IDEDistributionPipeline.log has the real error)."
    fi
}

# Copies Apple's .xcdistributionlogs bundles (one per export attempt) out of /var/folders,
# which macOS cleans out after a few days, into the output folder next to our own logs.
save_distribution_logs() {
    local export_log="$1" destination="$2" bundle
    grep -o 'Created bundle at path "[^"]*"' "${export_log}" 2>/dev/null \
        | sed 's/^Created bundle at path "//; s/"$//' \
        | while IFS= read -r bundle; do
            if [[ -d "${bundle}" ]]; then
                mkdir -p "${destination}"
                cp -R "${bundle}" "${destination}/"
            fi
        done
}

# Confirms a "successful" export really did what was asked, rather than trusting the exit
# status alone: the upload receipt line for uploads, or a signed package for local exports.
verify_export() {
    local export_log="$1" export_path="$2" package authority scratch_dir
    grep -q '\*\* EXPORT SUCCEEDED \*\*' "${export_log}" || { log "   xcodebuild did not report EXPORT SUCCEEDED."; return 1; }
    if ${UPLOAD}; then
        grep -q '^Uploaded ' "${export_log}" || { log "   No 'Uploaded …' line in the log; the upload may not have happened."; return 1; }
        log "   $(grep '^Uploaded ' "${export_log}" | tail -n 1)"
        return 0
    fi
    package="$(find "${export_path}" -maxdepth 1 \( -name '*.ipa' -o -name '*.pkg' \) | head -n 1)"
    [[ -n "${package}" ]] || { log "   No .ipa or .pkg in ${export_path}."; return 1; }
    if [[ "${package}" == *.pkg ]]; then
        authority="$(pkgutil --check-signature "${package}" 2>/dev/null | grep -m 1 '1\. ' | sed 's/^ *1\. //')"
    else
        scratch_dir="$(mktemp -d)"
        unzip -q "${package}" -d "${scratch_dir}"
        authority="$(codesign -dvv "${scratch_dir}"/Payload/*.app 2>&1 | grep -m 1 '^Authority=' | sed 's/^Authority=//')"
        rm -rf "${scratch_dir}"
    fi
    log "   Package: ${package##*/}, signed by: ${authority:-unknown}"
    [[ -n "${authority}" ]]
}

# MARK: - Banner and preflight

GIT_COMMIT="$(git -C "${PROJECT_ROOT}" rev-parse --short HEAD 2>/dev/null || echo "unknown")"

echo "========================================"
if ${PREFLIGHT_ONLY}; then
    echo " HeckYeahTV → App Store Connect (preflight only)"
else
    echo " HeckYeahTV → App Store Connect"
    echo "  Build version : ${BUILD_VERSION}"
    echo "  Targets       : ${SELECTED_TARGETS[*]}"
    echo "  Upload        : ${UPLOAD}"
    echo "  Commit        : ${GIT_COMMIT}"
    echo "  Output        : ${OUTPUT_DIR}"
fi
echo "  Started       : $(date '+%Y-%m-%d %H:%M:%S %Z')"
echo "  Secrets file  : ${ENV_FILE_STATUS}"
echo "  Auth          : $([[ "${AUTH_MODE}" == "api-key" ]] && echo "API key ${ASC_KEY_ID}" || echo "Xcode account")"
echo "  Signing       : $([[ "${SIGN_MODE}" == "build-keychain" ]] && echo "build keychain" || echo "login keychain")"
echo "  Log           : ${RUN_LOG}"
echo "========================================"

if ! ${PREFLIGHT_ONLY}; then
    # A date other than today is only a warning: re-running a failed upload just after
    # midnight, for example, legitimately uses yesterday's date.
    if [[ "${VERSION_DATE}" != "$(date +%Y%m%d)" ]]; then
        log "⚠️  Build version date ${VERSION_DATE} is not today ($(date +%Y%m%d))."
    fi
    # Uncommitted changes are a warning, not an error, but such a build can't be reproduced.
    if [[ -n "$(git -C "${PROJECT_ROOT}" status --porcelain 2>/dev/null)" ]]; then
        log "⚠️  Working tree has uncommitted changes."
    fi
fi

if ! run_preflight; then
    ${PREFLIGHT_ONLY} || echo "PREFLIGHT FAILED" > "${RESULT_FILE}"
    exit 1
fi
${PREFLIGHT_ONLY} && exit 0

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
# For each platform: archive → check the build number → export (and upload) → verify.
# A failure in one platform is recorded and the loop moves on, so one broken platform
# doesn't block the others. The exit status at the end reflects any failures.
# xcodebuild output goes to per-platform log files (it is very noisy). On failure, the
# last 30 lines and a diagnosis are printed, and the full log path is always printed.

SUCCEEDED=()
FAILED=()

for target in "${SELECTED_TARGETS[@]}"; do
    scheme="${target}_HeckYeahTV"
    archive_path="${ARCHIVE_DIR}/HeckYeahTV_${target}_${BUILD_VERSION}.xcarchive"
    export_path="${OUTPUT_DIR}/${target}"
    archive_log="${OUTPUT_DIR}/${target}-archive.log"
    export_log="${OUTPUT_DIR}/${target}-export.log"
    platform_started_at="$(date +%s)"

    echo ""
    log "▶︎ [${target}] Archiving ${scheme} (${BUILD_VERSION})…"
    log "   log: ${archive_log}"

    # Re-unlock per platform in case anything locked the keychain since the preflight.
    if ! unlock_build_keychain; then
        log "❌ [${target}] Could not unlock the build keychain."
        FAILED+=("${target}")
        continue
    fi

    # CURRENT_PROJECT_VERSION is overridden on the command line so the project file is never
    # modified. The app targets use generated Info.plists (no CFBundleVersion in the plist
    # files), so CFBundleVersion comes from this setting. Command-line build settings apply
    # to every target in the build, including Swift packages. That's harmless here.
    #
    # -allowProvisioningUpdates lets xcodebuild create or download certificates and profiles
    # through the API key (or Xcode account), the same as clicking through Xcode's dialogs.
    #
    # ${ARR[@]+"${ARR[@]}"} expands to nothing when the array is empty (the bash 3.2
    # workaround described at the top of the file).
    if ! xcodebuild archive \
            -project "${PROJECT_PATH}" \
            -scheme "${scheme}" \
            -configuration "${CONFIGURATION}" \
            -destination "generic/platform=${target}" \
            -archivePath "${archive_path}" \
            -allowProvisioningUpdates \
            ${AUTH_ARGS[@]+"${AUTH_ARGS[@]}"} \
            ${SIGN_ARGS[@]+"${SIGN_ARGS[@]}"} \
            CURRENT_PROJECT_VERSION="${BUILD_VERSION}" \
            > "${archive_log}" 2>&1; then
        log "❌ [${target}] Archive failed. Last lines of log:"
        tail -n 30 "${archive_log}"
        diagnose_log "${archive_log}"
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
        log "❌ [${target}] Archived CFBundleVersion is '${archived_version}', expected '${BUILD_VERSION}'."
        FAILED+=("${target}")
        continue
    fi
    log "✅ [${target}] Archived: ${archive_path}"

    if ${UPLOAD}; then
        log "▶︎ [${target}] Uploading to App Store Connect…"
    else
        log "▶︎ [${target}] Exporting (no upload)…"
    fi
    log "   log: ${export_log}"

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
    # Failures a retry can't fix (credentials, permissions, duplicate build number) are not
    # retried. Retrying is otherwise safe: if the first attempt did upload, the retry fails
    # with a "duplicate build" error rather than creating a second build.
    # `: >` truncates the log so it holds only this run's attempts.
    : > "${export_log}"
    export_failed=false
    if ! export_archive; then
        if is_permanent_failure "${export_log}"; then
            export_failed=true
        else
            log "⚠️  [${target}] Export/upload failed, retrying once…"
            export_archive || export_failed=true
        fi
    fi
    save_distribution_logs "${export_log}" "${OUTPUT_DIR}/${target}-distribution-logs"

    if ! ${export_failed} && ! verify_export "${export_log}" "${export_path}"; then
        export_failed=true
    fi
    if ${export_failed}; then
        log "❌ [${target}] Export/upload failed. Last lines of log:"
        tail -n 30 "${export_log}"
        diagnose_log "${export_log}"
        log "   Apple's distribution logs: ${OUTPUT_DIR}/${target}-distribution-logs"
        FAILED+=("${target}")
        continue
    fi

    elapsed=$(( $(date +%s) - platform_started_at ))
    if ${UPLOAD}; then
        log "✅ [${target}] Uploaded ${BUILD_VERSION} ($((elapsed / 60))m $((elapsed % 60))s)"
    else
        log "✅ [${target}] Exported: ${export_path} ($((elapsed / 60))m $((elapsed % 60))s)"
    fi
    SUCCEEDED+=("${target}")
done

# MARK: - Summary
#
# ${ARR[*]-none} prints "none" for an empty array (bash 3.2 safe). Exits 1 if any platform
# failed so callers (CI, other scripts) can detect partial failure. result.txt holds the same
# outcome in a fixed format for anything checking on an unattended run.

elapsed=$(( $(date +%s) - RUN_STARTED_AT ))
{
    for t in ${SUCCEEDED[@]+"${SUCCEEDED[@]}"}; do echo "${t} SUCCEEDED"; done
    for t in ${FAILED[@]+"${FAILED[@]}"}; do echo "${t} FAILED"; done
} > "${RESULT_FILE}"

echo ""
echo "========================================"
echo " Summary for ${BUILD_VERSION}"
echo "  Succeeded : ${SUCCEEDED[*]-none}"
echo "  Failed    : ${FAILED[*]-none}"
echo "  Duration  : $((elapsed / 60))m $((elapsed % 60))s"
echo "  Log       : ${RUN_LOG}"
echo "========================================"

[[ ${#FAILED[@]} -eq 0 ]] || exit 1
