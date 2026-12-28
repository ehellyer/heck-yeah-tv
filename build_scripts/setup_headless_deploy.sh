#!/usr/bin/env bash
#
# setup_headless_deploy.sh
#
# One-time setup so deploy_to_appstoreconnect.sh can run with no user interaction
# (locked screen, SSH session, no display). Run it at the Mac, while logged in.
# Run with -h or --help for usage. See build_scripts/README.md > Headless setup.
#
# It configures two independent things; pass either or both:
#   --api-key   App Store Connect API key, used for uploads and provisioning (replaces the
#               Xcode account, whose keychain token is unreadable while the screen is locked).
#   --p12       Apple Development identity, imported into a dedicated build keychain the
#               deploy script can unlock itself (the login keychain is locked over SSH).
#
# Everything is written under ~/.appstoreconnect (chmod 700), outside the repo and iCloud:
#   heckyeahtv.env                 settings read by the deploy script (chmod 600)
#   private_keys/AuthKey_<ID>.p8   copy of the API key (chmod 600)
# The build keychain is ~/Library/Keychains/heckyeahtv-build.keychain-db.
#
# Safe to re-run: re-running --api-key replaces the key settings; re-running --p12 imports the
# (renewed) identity into the existing build keychain.
#
# Bash 3.2 compatible, like the deploy script.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CONFIG_DIR="${HOME}/.appstoreconnect"
ENV_FILE="${HYTV_DEPLOY_ENV_FILE:-${CONFIG_DIR}/heckyeahtv.env}"
KEYS_DIR="${CONFIG_DIR}/private_keys"
BUILD_KEYCHAIN="${HOME}/Library/Keychains/heckyeahtv-build.keychain-db"

API_KEY_SOURCE=""
KEY_ID=""
ISSUER_ID=""
P12_PATH=""

usage() {
    cat <<EOF
Usage: $(basename "${BASH_SOURCE[0]}") [--api-key <AuthKey_XXXX.p8> --issuer-id <uuid> [--key-id <id>]]
                                [--p12 <identity.p12>]

One-time setup for unattended App Store Connect deploys. Run at the Mac, logged in.

Options:
  --api-key <file>   The .p8 file downloaded from App Store Connect > Users and Access >
                     Integrations > App Store Connect API. Copied to
                     ${KEYS_DIR}/ (chmod 600).
  --issuer-id <id>   The Issuer ID shown above the keys list on that page.
  --key-id <id>      The Key ID. Optional when the file still has its original name
                     (AuthKey_<KeyID>.p8).
  --p12 <file>       Your Apple Development identity, exported from Keychain Access as a
                     .p12. You will be asked for the password you gave it. Imported into
                     ${BUILD_KEYCHAIN}.
  -h, --help         Show this help and exit.

Finishes by running: deploy_to_appstoreconnect.sh --preflight
EOF
}

log() { echo "[$(date '+%H:%M:%S')] $*"; }
fail() { echo "[$(date '+%H:%M:%S')] ❌ $*" >&2; exit 1; }

for arg in "$@"; do
    if [[ "${arg}" == "-h" || "${arg}" == "--help" ]]; then
        usage
        exit 0
    fi
done

while [[ $# -gt 0 ]]; do
    case "$1" in
        --api-key)   [[ $# -ge 2 ]] || fail "Missing value for $1"; API_KEY_SOURCE="$2"; shift 2 ;;
        --issuer-id) [[ $# -ge 2 ]] || fail "Missing value for $1"; ISSUER_ID="$2"; shift 2 ;;
        --key-id)    [[ $# -ge 2 ]] || fail "Missing value for $1"; KEY_ID="$2"; shift 2 ;;
        --p12)       [[ $# -ge 2 ]] || fail "Missing value for $1"; P12_PATH="$2"; shift 2 ;;
        *)           usage; fail "Unknown argument: $1" ;;
    esac
done

[[ -n "${API_KEY_SOURCE}" || -n "${P12_PATH}" ]] || { usage; fail "Pass --api-key and/or --p12."; }

# MARK: - Settings file

mkdir -p "${CONFIG_DIR}" "${KEYS_DIR}"
chmod 700 "${CONFIG_DIR}" "${KEYS_DIR}"
if [[ ! -f "${ENV_FILE}" ]]; then
    (umask 077; cat > "${ENV_FILE}" <<EOF
# Settings for build_scripts/deploy_to_appstoreconnect.sh. Written by setup_headless_deploy.sh.
# Contains secrets: keep chmod 600, never copy into the repo or iCloud Drive.
EOF
    )
fi
chmod 600 "${ENV_FILE}"

# Reads one value back from the settings file (empty if absent). Mirrors the deploy script's
# parsing for the simple KEY='value' lines this script writes.
get_setting() {
    local line
    line="$(grep "^$1=" "${ENV_FILE}" | tail -n 1 || true)"
    line="${line#*=}"
    line="${line#\'}"
    echo "${line%\'}"
}

# Sets KEY='value' in the settings file, replacing any existing line for KEY. Writes through
# a temp file in the same directory so the file is never left half-written.
set_setting() {
    local key="$1" value="$2" temp_file
    [[ "${value}" != *"'"* ]] || fail "Value for ${key} contains a single quote, which the settings file can't hold."
    temp_file="$(mktemp "${CONFIG_DIR}/.heckyeahtv.env.XXXXXX")"
    grep -v "^${key}=" "${ENV_FILE}" > "${temp_file}" || true
    echo "${key}='${value}'" >> "${temp_file}"
    chmod 600 "${temp_file}"
    mv "${temp_file}" "${ENV_FILE}"
}

# MARK: - API key

if [[ -n "${API_KEY_SOURCE}" ]]; then
    log "App Store Connect API key"
    [[ -f "${API_KEY_SOURCE}" ]] || fail "Key file not found: ${API_KEY_SOURCE}"
    if [[ -z "${KEY_ID}" ]]; then
        key_file_name="$(basename "${API_KEY_SOURCE}")"
        [[ "${key_file_name}" =~ ^AuthKey_([A-Z0-9]+)\.p8$ ]] \
            || fail "Can't read the Key ID from '${key_file_name}'. Pass --key-id."
        KEY_ID="${BASH_REMATCH[1]}"
    fi
    [[ "${KEY_ID}" =~ ^[A-Z0-9]{10}$ ]] || fail "Key ID '${KEY_ID}' should be 10 uppercase letters/digits."
    [[ -n "${ISSUER_ID}" ]] || fail "--issuer-id is required with --api-key."
    [[ "${ISSUER_ID}" =~ ^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$ ]] \
        || fail "Issuer ID '${ISSUER_ID}' should look like xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx."
    /usr/bin/openssl pkey -in "${API_KEY_SOURCE}" -noout >/dev/null 2>&1 \
        || fail "${API_KEY_SOURCE} is not a readable private key."

    key_destination="${KEYS_DIR}/AuthKey_${KEY_ID}.p8"
    if [[ "$(cd "$(dirname "${API_KEY_SOURCE}")" && pwd)/$(basename "${API_KEY_SOURCE}")" != "${key_destination}" ]]; then
        cp "${API_KEY_SOURCE}" "${key_destination}"
    fi
    chmod 600 "${key_destination}"
    set_setting ASC_KEY_ID "${KEY_ID}"
    set_setting ASC_ISSUER_ID "${ISSUER_ID}"
    set_setting ASC_KEY_PATH "${key_destination}"
    log "   ✅ Key ${KEY_ID} stored at ${key_destination}"
    log "   ⚠️  Delete the downloaded copy (${API_KEY_SOURCE}) once the preflight passes."
fi

# MARK: - Build keychain

if [[ -n "${P12_PATH}" ]]; then
    log "Build keychain"
    [[ -f "${P12_PATH}" ]] || fail "Identity file not found: ${P12_PATH}"

    keychain_password="$(get_setting BUILD_KEYCHAIN_PASSWORD)"
    if [[ -f "${BUILD_KEYCHAIN}" ]]; then
        [[ -n "${keychain_password}" ]] \
            || fail "${BUILD_KEYCHAIN} exists but its password isn't in ${ENV_FILE}. Delete it with: security delete-keychain \"${BUILD_KEYCHAIN}\" and re-run."
        security unlock-keychain -p "${keychain_password}" "${BUILD_KEYCHAIN}" \
            || fail "The password in ${ENV_FILE} doesn't unlock ${BUILD_KEYCHAIN}. Delete the keychain and re-run."
        log "   Reusing existing keychain"
    else
        # A random password, stored only in the settings file. Nobody needs to type it.
        keychain_password="$(/usr/bin/openssl rand -base64 48 | tr -d '/+=\n' | cut -c 1-40)"
        security create-keychain -p "${keychain_password}" "${BUILD_KEYCHAIN}"
        log "   Created ${BUILD_KEYCHAIN}"
    fi
    # No auto-lock timeout and no lock on sleep. The deploy script unlocks it on each run.
    security set-keychain-settings "${BUILD_KEYCHAIN}"
    set_setting BUILD_KEYCHAIN_PATH "${BUILD_KEYCHAIN}"
    set_setting BUILD_KEYCHAIN_PASSWORD "${keychain_password}"

    # The .p12 password is read from the terminal without echoing, and only used for import.
    printf "Password for %s: " "$(basename "${P12_PATH}")"
    IFS= read -r -s p12_password
    echo ""
    security import "${P12_PATH}" -k "${BUILD_KEYCHAIN}" -f pkcs12 -P "${p12_password}" \
        -T /usr/bin/codesign -T /usr/bin/security \
        || fail "Import failed. Check the .p12 password."
    unset p12_password
    log "   ✅ Identity imported"

    # The partition list is what stops codesign from asking "codesign wants to access key…".
    # Without it, a locked-screen run waits forever on an invisible dialog.
    security set-key-partition-list -S apple-tool:,apple:,codesign: -s -k "${keychain_password}" "${BUILD_KEYCHAIN}" >/dev/null \
        || fail "Could not set the key partition list."
    log "   ✅ codesign allowed to use the key without prompting"

    # Add to the user keychain search list (keeping existing entries) so Xcode's automatic
    # signing can find the identity.
    if security list-keychains -d user | grep -q "${BUILD_KEYCHAIN}"; then
        log "   Already in the keychain search list"
    else
        search_list=()
        while IFS= read -r entry; do
            entry="$(echo "${entry}" | sed 's/^[[:space:]]*"//; s/"[[:space:]]*$//')"
            [[ -n "${entry}" ]] && search_list+=("${entry}")
        done < <(security list-keychains -d user)
        security list-keychains -d user -s ${search_list[@]+"${search_list[@]}"} "${BUILD_KEYCHAIN}"
        log "   ✅ Added to the keychain search list"
    fi
    log "   ⚠️  Delete the exported .p12 (${P12_PATH}) once the preflight passes."
fi

# MARK: - Verify

echo ""
log "Running the deploy script's preflight…"
echo ""
exec "${SCRIPT_DIR}/deploy_to_appstoreconnect.sh" --preflight
