#!/usr/bin/env bash
# bca-codes uninstaller for Ubuntu Linux
# Cleanly removes only files and configuration created by bca-codes.

set -euo pipefail

TMP_WORK_DIR=""

cleanup() {
    if [[ -n "${TMP_WORK_DIR:-}" && -d "${TMP_WORK_DIR:-}" ]]; then
        rm -rf -- "$TMP_WORK_DIR"
    fi
}
trap cleanup EXIT INT TERM

main() {
    local install_dir="$HOME/.local/share/bca-codes"
    local target_codes="$install_dir/codes.txt"
    local target_bin="$HOME/.local/bin/bcacodes"
    local marker_comment="# Managed by bca-codes installer"
    local path_start="# >>> bca-codes PATH >>>"
    local path_end="# <<< bca-codes PATH <<<"

    local removed_anything=false

    log() {
        printf '[bca-codes] %s\n' "$1"
    }

    warn() {
        printf '[bca-codes] Warning: %s\n' "$1" >&2
    }

    if [[ -z "${HOME:-}" ]]; then
        printf '[bca-codes] Error: HOME environment variable is not set.\n' >&2
        exit 1
    fi

    local cmd
    for cmd in awk cat grep mktemp rm rmdir; do
        if ! command -v "$cmd" >/dev/null 2>&1; then
            printf '[bca-codes] Error: Missing required command: %s\n' "$cmd" >&2
            exit 1
        fi
    done

    TMP_WORK_DIR="$(mktemp -d "${TMPDIR:-/tmp}/bca-codes-uninstall.XXXXXX")"

    # 1. Remove installed codes.txt and package directory (preserving any unrelated files)
    if [[ -f "$target_codes" || -L "$target_codes" ]]; then
        rm -f -- "$target_codes"
        log "Removed $target_codes"
        removed_anything=true
    fi

    if [[ -d "$install_dir" ]]; then
        if rmdir -- "$install_dir" 2>/dev/null; then
            log "Removed directory $install_dir"
            removed_anything=true
        else
            warn "Directory '$install_dir' was not removed because it contains files not created by bca-codes."
        fi
    fi

    # 2. Remove bcacodes command only if it belongs to bca-codes
    if [[ -e "$target_bin" || -L "$target_bin" ]]; then
        if [[ -f "$target_bin" ]] && grep -Fq "$marker_comment" "$target_bin"; then
            rm -f -- "$target_bin"
            log "Removed $target_bin"
            removed_anything=true
        else
            warn "Skipped '$target_bin' because it does not appear to be managed by bca-codes."
        fi
    fi

    # 3. Remove PATH configuration blocks created specifically by bca-codes
    remove_path_block() {
        local rc_file="$1"
        [[ -f "$rc_file" ]] || return 0
        grep -Fq "$path_start" "$rc_file" || return 0

        local tmp_rc="$TMP_WORK_DIR/rc.tmp"
        awk -v start="$path_start" -v end="$path_end" '
            !skip && $0 == "" {
                blank_count++
                next
            }
            !skip && $0 == start {
                skip = 1
                if (blank_count > 0) {
                    blank_count--
                }
                while (blank_count > 0) {
                    print ""
                    blank_count--
                }
                next
            }
            skip && $0 == end {
                skip = 0
                next
            }
            skip {
                next
            }
            {
                while (blank_count > 0) {
                    print ""
                    blank_count--
                }
                print
            }
            END {
                while (blank_count > 0) {
                    print ""
                    blank_count--
                }
            }
        ' "$rc_file" > "$tmp_rc"

        cat -- "$tmp_rc" > "$rc_file"
        rm -f -- "$tmp_rc"
        log "Removed bca-codes PATH configuration from $rc_file"
        removed_anything=true
    }

    local rc
    for rc in "$HOME/.bashrc" "$HOME/.profile" "$HOME/.bash_profile" "$HOME/.zshrc"; do
        remove_path_block "$rc"
    done

    # 4. Remove package-specific temporary files owned by current user
    local base_tmp="${TMPDIR:-/tmp}"
    local leftover
    if [[ -d "$base_tmp" ]]; then
        shopt -s nullglob
        for leftover in "$base_tmp"/bca-codes.*; do
            if [[ "$leftover" != "$TMP_WORK_DIR" && -O "$leftover" ]]; then
                rm -rf -- "$leftover"
                log "Removed leftover temporary item $leftover"
                removed_anything=true
            fi
        done
        shopt -u nullglob
    fi

    if [[ "$removed_anything" == true ]]; then
        log "Uninstallation complete."
    else
        log "bca-codes is not installed. Nothing to remove."
    fi
}

main "$@"
