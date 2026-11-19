#!/bin/bash
set -euo pipefail

usage() {
    cat >&2 <<'USAGE'
usage: Tools/with-user-defaults.sh -- <command...>

Runs the command with the ComicsViewer2 UserDefaults domain backed up and
restored afterwards. The domain is restored on success, failure, or interrupt.
USAGE
}

if [[ $# -lt 2 || "$1" != "--" ]]; then
    usage
    exit 2
fi

shift
if [[ $# -eq 0 ]]; then
    usage
    exit 2
fi

domain="${CV2_DEFAULTS_DOMAIN:-net.wizard-limit.comicsviewer2}"
work_dir="$(mktemp -d "${TMPDIR:-/tmp}/comicsviewer2-defaults.XXXXXX")"
backup="$work_dir/backup.plist"
had_domain=0
backup_ready=0
cleanup_done=0

domain_exists() {
    defaults read "$domain" >/dev/null 2>&1
}

remove_domain_file() {
    case "$domain" in
        */*) ;;
        *) rm -f "${HOME}/Library/Preferences/${domain}.plist" ;;
    esac
}

cleanup() {
    status=$?
    trap - EXIT INT TERM HUP

    if [[ $cleanup_done -eq 1 ]]; then
        exit "$status"
    fi
    cleanup_done=1

    if [[ $backup_ready -eq 1 ]]; then
        if ! defaults delete "$domain" >/dev/null 2>&1; then
            :
        fi
        if ! defaults import "$domain" "$backup" >/dev/null 2>&1; then
            echo "error: failed to restore UserDefaults domain: $domain" >&2
            rm -rf "$work_dir"
            exit 1
        fi
    elif [[ $had_domain -eq 0 ]]; then
        # The command may have created the domain. Return to the original state.
        defaults delete "$domain" >/dev/null 2>&1 || true
        remove_domain_file
        if domain_exists; then
            echo "error: failed to remove test-created UserDefaults domain: $domain" >&2
            rm -rf "$work_dir"
            exit 1
        fi
    fi

    rm -rf "$work_dir"
    exit "$status"
}

trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
trap 'exit 129' HUP

if domain_exists; then
    if ! defaults export "$domain" "$backup" >/dev/null 2>&1; then
        echo "error: failed to back up UserDefaults domain: $domain" >&2
        exit 1
    fi
    had_domain=1
    backup_ready=1
fi

"$@"
