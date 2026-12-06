#!/usr/bin/env bash
# bca-codes installer for Ubuntu Linux
# Installs codes.txt to ~/.local/share/bca-codes/ and the bcacodes command to ~/.local/bin/

set -euo pipefail

TMP_WORK_DIR=""

cleanup() {
    if [[ -n "${TMP_WORK_DIR:-}" && -d "${TMP_WORK_DIR:-}" ]]; then
        rm -rf -- "$TMP_WORK_DIR"
    fi
}
trap cleanup EXIT INT TERM

main() {
    local repo_owner="GITHUB_USERNAME"
    local repo_name="bca-codes"
    local repo_branch="main"
    local default_url="https://raw.githubusercontent.com/${repo_owner}/${repo_name}/${repo_branch}/codes.txt"
    local codes_url="${BCA_CODES_SOURCE_URL:-$default_url}"

    local install_dir="$HOME/.local/share/bca-codes"
    local bin_dir="$HOME/.local/bin"
    local target_codes="$install_dir/codes.txt"
    local target_bin="$bin_dir/bcacodes"
    local marker_comment="# Managed by bca-codes installer"
    local path_start="# >>> bca-codes PATH >>>"
    local path_end="# <<< bca-codes PATH <<<"

    local tmp_codes=""
    local tmp_bin=""

    log() {
        printf '[bca-codes] %s\n' "$1"
    }

    err() {
        printf '[bca-codes] Error: %s\n' "$1" >&2
    }

    # 1. Environment and dependency checks
    if [[ -z "${HOME:-}" ]]; then
        err "HOME environment variable is not set."
        exit 1
    fi

    local missing=()
    local cmd
    for cmd in curl mktemp mkdir chmod mv rm cat grep head tr wc; do
        if ! command -v "$cmd" >/dev/null 2>&1; then
            missing+=("$cmd")
        fi
    done

    if [[ ${#missing[@]} -gt 0 ]]; then
        err "Missing required command(s): ${missing[*]}"
        if [[ " ${missing[*]} " == *" curl "* ]]; then
            printf 'Install curl on Ubuntu with: sudo apt update && sudo apt install -y curl\n' >&2
        fi
        exit 1
    fi

    # 2. Validate download URL (configured and HTTPS)
    if [[ "$codes_url" == *"GITHUB_USERNAME"* ]]; then
        err "GitHub username placeholder (GITHUB_USERNAME) is not configured in install.sh."
        printf 'Replace GITHUB_USERNAME in install.sh with your GitHub username before publishing.\n' >&2
        exit 1
    fi

    if [[ "$codes_url" != https://* ]]; then
        err "Refusing insecure download URL (HTTPS is required): $codes_url"
        exit 1
    fi

    # 3. Avoid overwriting unrelated files
    if [[ -e "$target_bin" || -L "$target_bin" ]]; then
        if [[ ! -f "$target_bin" ]] || ! grep -Fq "$marker_comment" "$target_bin"; then
            err "Existing file at '$target_bin' was not created by bca-codes. Aborting to avoid overwriting it."
            exit 1
        fi
    fi

    # 4. Download codes.txt to a secure temporary location
    TMP_WORK_DIR="$(mktemp -d "${TMPDIR:-/tmp}/bca-codes.XXXXXX")"
    tmp_codes="$TMP_WORK_DIR/codes.txt"
    tmp_bin="$TMP_WORK_DIR/bcacodes"

    log "Downloading codes.txt from ${codes_url}..."
    if ! curl -fsSL --proto '=https' --tlsv1.2 -o "$tmp_codes" -- "$codes_url"; then
        err "Failed to download codes.txt from $codes_url"
        exit 1
    fi

    # 5. Validate downloaded file
    if [[ ! -f "$tmp_codes" || ! -s "$tmp_codes" ]]; then
        err "Downloaded file is empty or missing."
        exit 1
    fi

    if head -n 5 "$tmp_codes" | grep -qiE '^\s*<!doctype\s+html|^\s*<html'; then
        err "Downloaded content appears to be an HTML error page instead of codes.txt."
        exit 1
    fi

    local nul_count
    nul_count="$(LC_ALL=C tr -cd '\0' < "$tmp_codes" | wc -c | tr -d '[:space:]')"
    if [[ "$nul_count" -ne 0 ]]; then
        err "Downloaded file contains NUL bytes and is not a valid text file."
        exit 1
    fi

    local line_count
    line_count="$(wc -l < "$tmp_codes" | tr -d '[:space:]')"
    if [[ "$line_count" -lt 1 ]]; then
        err "Downloaded text file is empty."
        exit 1
    fi

    # 6. Install files into user directories without sudo
    mkdir -p -- "$install_dir" "$bin_dir"

    local action="Installed"
    if [[ -f "$target_codes" ]]; then
        action="Updated"
    fi

    chmod 0644 "$tmp_codes"
    mv -f -- "$tmp_codes" "$target_codes"

    cat > "$tmp_bin" <<'EOF'
#!/usr/bin/env bash
# Managed by bca-codes installer

set -euo pipefail

CODES_FILE="$HOME/.local/share/bca-codes/codes.txt"

show_help() {
    cat <<'HELP'
bca-codes - Display BCA C Programming Practical Slip Solutions

Usage:
  bcacodes            Display the full contents of codes.txt
  bcacodes --path     Print the path to the installed codes.txt file
  bcacodes --help     Show this help message
HELP
}

case "${1:-}" in
    "")
        if [[ ! -f "$CODES_FILE" ]]; then
            printf 'Error: codes.txt not found at %s\n' "$CODES_FILE" >&2
            printf 'Try reinstalling bca-codes.\n' >&2
            exit 1
        fi
        cat -- "$CODES_FILE"
        ;;
    --help|-h)
        if [[ $# -gt 1 ]]; then
            printf 'Error: unexpected argument: %s\n' "$2" >&2
            exit 1
        fi
        show_help
        ;;
    --path)
        if [[ $# -gt 1 ]]; then
            printf 'Error: unexpected argument: %s\n' "$2" >&2
            exit 1
        fi
        if [[ ! -f "$CODES_FILE" ]]; then
            printf 'Error: codes.txt not found at %s\n' "$CODES_FILE" >&2
            exit 1
        fi
        printf '%s\n' "$CODES_FILE"
        ;;
    *)
        printf 'Error: unknown option: %s\n' "$1" >&2
        printf "Run 'bcacodes --help' for usage.\n" >&2
        exit 1
        ;;
esac
EOF
    chmod 0755 "$tmp_bin"
    mv -f -- "$tmp_bin" "$target_bin"

    # 7. Safely configure PATH for newly opened terminals if needed
    ensure_path_in_rc() {
        local rc_file="$1"
        if [[ ! -f "$rc_file" ]]; then
            : > "$rc_file"
        fi
        if grep -Fq "$path_start" "$rc_file"; then
            return 1
        fi
        {
            printf '\n%s\n' "$path_start"
            printf 'case ":$PATH:" in\n'
            printf '  *":$HOME/.local/bin:"*) ;;\n'
            printf '  *) export PATH="$HOME/.local/bin:$PATH" ;;\n'
            printf 'esac\n'
            printf '%s\n' "$path_end"
        } >> "$rc_file"
        return 0
    }

    local updated_rcs=()
    local needs_path_config=false
    if [[ ":$PATH:" != *":$bin_dir:"* ]]; then
        needs_path_config=true
    fi

    if [[ "$needs_path_config" == true ]]; then
        if ensure_path_in_rc "$HOME/.bashrc"; then
            updated_rcs+=("$HOME/.bashrc")
        fi
        if [[ -f "$HOME/.bash_profile" ]]; then
            if ! grep -Fq '.local/bin' "$HOME/.bash_profile"; then
                if ensure_path_in_rc "$HOME/.bash_profile"; then
                    updated_rcs+=("$HOME/.bash_profile")
                fi
            fi
        elif [[ -f "$HOME/.profile" ]]; then
            if ! grep -Fq '.local/bin' "$HOME/.profile"; then
                if ensure_path_in_rc "$HOME/.profile"; then
                    updated_rcs+=("$HOME/.profile")
                fi
            fi
        else
            if ensure_path_in_rc "$HOME/.profile"; then
                updated_rcs+=("$HOME/.profile")
            fi
        fi
    fi

    log "${action} successfully."
    log "  codes.txt : $target_codes"
    log "  command   : $target_bin"

    if [[ ${#updated_rcs[@]} -gt 0 ]]; then
        log "Updated PATH in: ${updated_rcs[*]}"
        log "Added guarded block '# >>> bca-codes PATH >>>' for '$bin_dir'."
        log "To use 'bcacodes' in this current terminal, run: export PATH=\"\$HOME/.local/bin:\$PATH\""
        log "Newly opened terminals will have 'bcacodes' available automatically."
    elif [[ "$needs_path_config" == true ]]; then
        log "PATH configuration is already present in your shell startup files."
        log "To use 'bcacodes' in this current terminal, run: export PATH=\"\$HOME/.local/bin:\$PATH\""
    else
        log "'$bin_dir' is already in your PATH. Run 'bcacodes' to view your codes."
    fi
}

main "$@"
