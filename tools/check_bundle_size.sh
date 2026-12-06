#!/usr/bin/env bash
# Enforce the strict < 50 MiB (52,428,800 bytes) release artifact size budget.
#
# Usage:
#   tools/check_bundle_size.sh [--max-bytes BYTES] <file-or-dir> [...]
#
# Works on Linux (GNU stat), macOS (BSD stat), and Windows Git Bash.

set -euo pipefail

MAX_BYTES=$((50 * 1024 * 1024)) # 52,428,800 bytes (strictly less than 50 MiB)

usage() {
    cat <<'EOF'
Usage: tools/check_bundle_size.sh [--max-bytes BYTES] <artifact-or-dir> [...]

Verifies every release artifact is non-empty and strictly smaller than the
size limit (default: 52428800 bytes / 50 MiB).
EOF
}

file_size_bytes() {
    local target="$1"
    if stat -c%s "$target" >/dev/null 2>&1; then
        stat -c%s "$target"
    elif stat -f%z "$target" >/dev/null 2>&1; then
        stat -f%z "$target"
    else
        wc -c < "$target" | tr -d '[:space:]'
    fi
}

TARGETS=()
while [[ $# -gt 0 ]]; do
    case "$1" in
        --max-bytes)
            if [[ $# -lt 2 ]]; then
                echo "ERROR: --max-bytes requires an integer argument" >&2
                exit 2
            fi
            MAX_BYTES="$2"
            shift 2
            ;;
        -h|--help)
            usage
            exit 0
            ;;
        *)
            TARGETS+=("$1")
            shift
            ;;
    esac
done

if [[ ${#TARGETS[@]} -eq 0 ]]; then
    echo "ERROR: at least one artifact file or directory must be provided." >&2
    usage >&2
    exit 2
fi

if ! [[ "$MAX_BYTES" =~ ^[0-9]+$ ]] || [[ "$MAX_BYTES" -le 0 ]]; then
    echo "ERROR: --max-bytes must be a positive integer (got: $MAX_BYTES)" >&2
    exit 2
fi

FILES=()
for target in "${TARGETS[@]}"; do
    if [[ -f "$target" ]]; then
        FILES+=("$target")
    elif [[ -d "$target" ]]; then
        while IFS= read -r -d '' found; do
            case "$found" in
                *.sha256|*.sha256sum|*SHA256SUMS*) continue ;;
            esac
            FILES+=("$found")
        done < <(find "$target" -maxdepth 2 -type f -print0 | sort -z)
    else
        echo "FAIL: artifact path does not exist: $target" >&2
        exit 1
    fi
done

if [[ ${#FILES[@]} -eq 0 ]]; then
    echo "FAIL: no artifact files found in the specified target(s)." >&2
    exit 1
fi

MAX_MIB="$(awk -v b="$MAX_BYTES" 'BEGIN { printf "%.2f", b / (1024 * 1024) }')"
echo "Checking ${#FILES[@]} artifact(s) against strict limit: < ${MAX_MIB} MiB (${MAX_BYTES} bytes)"

FAILED=0
for artifact in "${FILES[@]}"; do
    size_bytes="$(file_size_bytes "$artifact")"
    size_mib="$(awk -v b="$size_bytes" 'BEGIN { printf "%.2f", b / (1024 * 1024) }')"
    pct="$(awk -v b="$size_bytes" -v m="$MAX_BYTES" 'BEGIN { printf "%.1f", (b * 100.0) / m }')"

    if [[ "$size_bytes" -le 0 ]]; then
        printf "  [FAIL] %-55s %8s MiB (%d bytes) — artifact is empty\n" "$artifact" "$size_mib" "$size_bytes" >&2
        FAILED=1
    elif [[ "$size_bytes" -ge "$MAX_BYTES" ]]; then
        printf "  [FAIL] %-55s %8s MiB (%d bytes, %s%%) — EXCEEDS < %s MiB budget\n" "$artifact" "$size_mib" "$size_bytes" "$pct" "$MAX_MIB" >&2
        FAILED=1
    else
        printf "  [PASS] %-55s %8s MiB (%d bytes, %s%% of budget)\n" "$artifact" "$size_mib" "$size_bytes" "$pct"
    fi
done

if [[ "$FAILED" -ne 0 ]]; then
    echo "ERROR: bundle size budget check failed." >&2
    exit 1
fi

echo "OK: all ${#FILES[@]} artifact(s) are strictly under ${MAX_MIB} MiB."
