#!/usr/bin/env bash
#
# Benchmarks gnark-crypto's secp256k1 multi-scalar multiplication (MSM)
# against a naive loop of single scalar multiplications, for n = 2, 4, ..., 1024.
#
# Outputs a Markdown table with mean times (in microseconds) parsed from
# `go test -bench` output (which reports ns/op).
#
# Both MSM and naive run single-threaded for a fair comparison
# (MultiExpConfig{NbTasks: 1}).
#
# Requires: go, awk.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR"

for tool in go awk; do
    if ! command -v "$tool" >/dev/null 2>&1; then
        echo "Missing required tool: $tool" >&2
        exit 1
    fi
done

OUT="$(mktemp -t gnark-bench.XXXXXX)"
trap 'rm -f "$OUT"' EXIT

echo "Running gnark-crypto secp256k1 MSM benchmarks (this takes ~1-2 minutes)..." >&2
# Note: Go has no separate "release" mode -- `go test` always builds with full
# optimizations + inlining by default. The explicit -gcflags='all=-N -l' opt-out
# (which we do NOT pass) makes this same bench ~12x slower at n=64, confirming
# that the numbers below are optimized.
go test -run='^$' -bench='^BenchmarkMSMSizes$' -benchtime=2s -count=1 \
    ./ecc/secp256k1 | tee "$OUT" >&2

# Parse lines like:
#   BenchmarkMSMSizes/multimult/1024-10  500  4717821 ns/op
# Extract: kind ("multimult" or "naive"), n, ns/op.
parse() {
    local kind="$1" n="$2"
    awk -v K="$kind" -v N="$n" '
        $1 ~ "^BenchmarkMSMSizes/"K"/"N"-" {
            # ns/op is the field whose next token is "ns/op"
            for (i = 1; i <= NF; i++) {
                if ($i == "ns/op") { print $(i-1); exit }
            }
        }
    ' "$OUT"
}

ns_to_us() {
    awk -v X="$1" 'BEGIN { if (X == "") { print "NA" } else { printf "%.3f", X / 1000.0 } }'
}

echo
echo "| n    | MSM (µs)   | Naive (µs) | Speedup | MSM µs / n  | Naive µs / n |"
echo "|-----:|-----------:|-----------:|--------:|------------:|-------------:|"
for n in 2 4 8 16 32 64 128 256 512 1024; do
    msm_ns=$(parse multimult "$n")
    naive_ns=$(parse naive "$n")
    msm_us=$(ns_to_us "$msm_ns")
    naive_us=$(ns_to_us "$naive_ns")
    if [[ "$msm_us" != "NA" && "$naive_us" != "NA" ]]; then
        speedup=$(awk -v a="$naive_us" -v b="$msm_us" 'BEGIN { printf "%.2f", a/b }')
        msm_per_n=$(awk -v a="$msm_us" -v n="$n" 'BEGIN { printf "%.3f", a/n }')
        naive_per_n=$(awk -v a="$naive_us" -v n="$n" 'BEGIN { printf "%.3f", a/n }')
        printf "| %4d | %10s | %10s | %6sx | %11s | %12s |\n" \
            "$n" "$msm_us" "$naive_us" "$speedup" "$msm_per_n" "$naive_per_n"
    else
        printf "| %4d | %10s | %10s |       - |           - |            - |\n" \
            "$n" "$msm_us" "$naive_us"
    fi
done
