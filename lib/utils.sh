#!/bin/bash

# Utility functions for TrustArc CLI
# This file contains color codes, print functions, and configuration management

# Color codes for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
MAGENTA='\033[0;35m'
GRAY='\033[0;90m'
BOLD='\033[1m'
DIM='\033[2m'
NC='\033[0m' # No Color

# Configuration file
CONFIG_FILE="$HOME/.trustarc-cli-config"

# Print colored output with boxes and formatting
print_info() {
    printf "${CYAN}[INFO]${NC} %s\n" "$1"
}

print_success() {
    printf "${GREEN}[OK]${NC}   %s\n" "$1"
}

print_warning() {
    printf "${YELLOW}[WARN]${NC} %s\n" "$1"
}

print_error() {
    printf "${RED}[ERR]${NC}  %s\n" "$1"
}

print_step() {
    printf "${BOLD}${BLUE}=>${NC} %s\n" "$1"
}

print_substep() {
    printf "  ${DIM}•${NC} %s\n" "$1"
}

print_header() {
    local title="$1"
    local width=60
    local padding=$(( (width - ${#title} - 2) / 2 ))

    echo ""
    printf "${BOLD}${BLUE}"
    printf '╭'
    printf '─%.0s' $(seq 1 $((width - 2)))
    printf '╮\n'
    printf '│'
    printf ' %.0s' $(seq 1 $padding)
    printf "%s" "$title"
    printf ' %.0s' $(seq 1 $((width - ${#title} - padding - 2)))
    printf '│\n'
    printf '╰'
    printf '─%.0s' $(seq 1 $((width - 2)))
    printf '╯\n'
    printf "${NC}"
    echo ""
}

print_divider() {
    printf "${DIM}"
    printf '─%.0s' $(seq 1 60)
    printf "${NC}\n"
}

# Keys the CLI persists in $CONFIG_FILE. load_config only ever assigns these, so a
# tampered or hand-edited config file can't overwrite PATH, IFS, function names, etc.
# Add new keys here when a new save_config call is introduced.
CONFIG_KEYS="TRUSTARC_TOKEN MAC_DOMAIN WEBSITE LAST_PLATFORM SDK_STREAM \
ANDROID_SAMPLE_SDK_ENV ANDROID_SAMPLE_SDK_VERSION \
REACT_SAMPLE_SDK_ENV REACT_SAMPLE_SDK_VERSION \
IOS_SAMPLE_SDK_VERSION FLUTTER_SAMPLE_SDK_VERSION"

# Returns 0 when $1 is a key the CLI is allowed to persist/load.
_is_config_key() {
    case "$1" in
        ''|[!A-Za-z_]*|*[!A-Za-z0-9_]*) return 1 ;;
    esac
    case " $CONFIG_KEYS " in
        *" $1 "*) return 0 ;;
    esac
    return 1
}

# Save configuration.
# Values are written single-quoted (embedded ' becomes '\''), so the file stays a
# valid, inert shell assignment for older CLI releases that still `source` it, and
# is read back literally by load_config below.
save_config() {
    local key="$1"
    local value="$2"

    if ! _is_config_key "$key"; then
        print_warning "Refusing to save unknown config key: $key"
        return 1
    fi

    # A value is one line; drop CR/LF so it can't inject extra entries.
    value=$(printf '%s' "$value" | tr -d '\r\n')

    local quoted
    quoted="'$(printf '%s' "$value" | sed "s/'/'\\\\''/g")'"

    local tmp
    tmp=$(umask 077 && mktemp "${CONFIG_FILE}.XXXXXX") || {
        print_error "Could not write configuration file: $CONFIG_FILE"
        return 1
    }

    # Copy every other entry, then append the new one (last entry wins on load).
    if [ -f "$CONFIG_FILE" ]; then
        grep -v "^${key}=" "$CONFIG_FILE" > "$tmp" 2>/dev/null || true
    fi
    printf '%s=%s\n' "$key" "$quoted" >> "$tmp"

    # The file holds the GitHub token, keep it owner-only.
    chmod 600 "$tmp" 2>/dev/null || true
    mv -f "$tmp" "$CONFIG_FILE"
    # Older releases left a world-readable .bak copy (with the token) next to the config.
    rm -f "${CONFIG_FILE}.bak" 2>/dev/null || true
}

# Load configuration.
# Parses KEY=VALUE lines without executing anything (the file used to be
# `source`d, which ran any $(...) or `...` in a value). Accepts the old
# unquoted format, single-quoted values (including the '\'' escape that
# save_config writes) and double-quoted values. Unknown keys, comments and
# malformed lines are ignored.
load_config() {
    [ -f "$CONFIG_FILE" ] || return 0

    local line key value
    # shellcheck disable=SC1003 # literal backslashes, not attempted quote escapes
    local sq="'" sq_esc="'\\''" dq='"' dq_esc='\"' bs='\' bs_esc='\\'
    while IFS= read -r line || [ -n "$line" ]; do
        line="${line%$'\r'}"
        # Trim leading whitespace and an optional "export " prefix.
        line="${line#"${line%%[![:space:]]*}"}"
        case "$line" in
            ''|'#'*) continue ;;
            'export '*) line="${line#export }" ;;
        esac
        case "$line" in
            *=*) ;;
            *) continue ;;
        esac

        key="${line%%=*}"
        value="${line#*=}"
        _is_config_key "$key" || continue

        # Trim trailing whitespace from the value.
        value="${value%"${value##*[![:space:]]}"}"

        if [ "${#value}" -ge 2 ] && [ "${value:0:1}" = "'" ] && [ "${value: -1}" = "'" ]; then
            value="${value:1:${#value}-2}"
            # Undo save_config's '\'' escape.
            value="${value//"$sq_esc"/$sq}"
        elif [ "${#value}" -ge 2 ] && [ "${value:0:1}" = '"' ] && [ "${value: -1}" = '"' ]; then
            value="${value:1:${#value}-2}"
            value="${value//"$dq_esc"/$dq}"
            value="${value//"$bs_esc"/$bs}"
        fi

        # Assign literally; printf -v never evaluates the value.
        printf -v "$key" '%s' "$value"
    done < "$CONFIG_FILE"
}

# Normalize user-entered domain/website values.
# Adds https:// when no scheme is provided.
normalize_https_url() {
    local value="$1"

    # Trim leading/trailing whitespace
    value=$(printf "%s" "$value" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')

    if [ -z "$value" ]; then
        echo ""
        return 0
    fi

    case "$value" in
        http://*|https://*)
            echo "$value"
            ;;
        *://*)
            # Preserve non-http schemes if explicitly provided.
            echo "$value"
            ;;
        *)
            echo "https://$value"
            ;;
    esac
}
