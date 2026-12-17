#!/bin/sh
# Regression tests for WARP-MASQUE's PassWall mark bypass guard.
set -eu
GUARD="${1:-openwrt/files/warp-masque-passwall-guard}"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT HUP INT TERM
mkdir -p "$TMP/bin"
export NFT_TEST_STATE="$TMP/rules"
export NFT_TABLE_PRESENT=1

cat > "$TMP/bin/nft" <<'MOCK'
#!/bin/sh
STATE="$NFT_TEST_STATE"
[ -f "$STATE" ] || : > "$STATE"
if [ "$1" = "-a" ]; then shift; fi
if [ "$1" = "list" ] && [ "$2" = "table" ] && [ "$3" = "inet" ] && [ "$4" = "passwall" ]; then
    [ "$NFT_TABLE_PRESENT" = "1" ]
    exit $?
fi
if [ "$1" = "list" ] && [ "$2" = "chain" ]; then
    chain="$5"
    while IFS='|' read -r c handle rule; do
        [ "$c" = "$chain" ] && printf '%s # handle %s\n' "$rule" "$handle"
    done < "$STATE"
    case "$chain" in
        PSW_OUTPUT_MANGLE|PSW_OUTPUT_NAT|PSW_OUTPUT_MANGLE_V6)
            [ "$NFT_NO_CHAINS" != "1" ] ;;
        *) exit 1 ;;
    esac
    exit $?
fi
if [ "$1" = "insert" ] && [ "$2" = "rule" ]; then
    [ "$NFT_FAIL_INSERT" != "1" ] || exit 1
    chain="$5"
    mark="$8"
    comment="${11}"
    handle="$(($(wc -l < "$STATE") + 1))"
    printf '%s|%s|meta mark %s return comment "%s"\n' "$chain" "$handle" "$mark" "$comment" >> "$STATE"
    exit 0
fi
if [ "$1" = "delete" ] && [ "$2" = "rule" ]; then
    chain="$5"
    handle="$7"
    grep -v "^$chain|$handle|" "$STATE" > "$STATE.tmp" || true
    mv "$STATE.tmp" "$STATE"
    exit 0
fi
exit 1
MOCK
chmod 0755 "$TMP/bin/nft"

run_guard() { PATH="$TMP/bin:$PATH" WARP_MASQUE_GUARD_WAIT=0 sh "$GUARD" "$1"; }

: > "$NFT_TEST_STATE"
run_guard once
run_guard once
[ "$(grep -c '^PSW_OUTPUT_MANGLE|' "$NFT_TEST_STATE")" -eq 1 ]
[ "$(grep -c '^PSW_OUTPUT_NAT|' "$NFT_TEST_STATE")" -eq 1 ]
[ "$(grep -c '^PSW_OUTPUT_MANGLE_V6|' "$NFT_TEST_STATE")" -eq 1 ]
run_guard cleanup
[ ! -s "$NFT_TEST_STATE" ]

# Preserve a pre-existing manual rule (including a zero-padded mark).
printf '%s\n' 'PSW_OUTPUT_MANGLE|77|meta mark 0x00004f52 return' > "$NFT_TEST_STATE"
run_guard once
[ "$(grep -c '^PSW_OUTPUT_MANGLE|' "$NFT_TEST_STATE")" -eq 1 ]
[ "$(grep -c '^PSW_OUTPUT_NAT|' "$NFT_TEST_STATE")" -eq 1 ]
run_guard cleanup
[ "$(grep -c '^PSW_OUTPUT_MANGLE|' "$NFT_TEST_STATE")" -eq 1 ]
! grep -q '^PSW_OUTPUT_NAT|' "$NFT_TEST_STATE"
! grep -q '^PSW_OUTPUT_MANGLE_V6|' "$NFT_TEST_STATE"

# Unsupported chain layout and insertion errors must fail closed.
: > "$NFT_TEST_STATE"
if NFT_NO_CHAINS=1 PATH="$TMP/bin:$PATH" WARP_MASQUE_GUARD_WAIT=0 sh "$GUARD" once; then
    echo "guard unexpectedly accepted unsupported PassWall chain layout" >&2
    exit 1
fi
if NFT_FAIL_INSERT=1 PATH="$TMP/bin:$PATH" WARP_MASQUE_GUARD_WAIT=0 sh "$GUARD" once; then
    echo "guard unexpectedly accepted failed nft insertion" >&2
    exit 1
fi

# No PassWall nft table means there is no PassWall OUTPUT chain to bypass.
NFT_TABLE_PRESENT=0 PATH="$TMP/bin:$PATH" WARP_MASQUE_GUARD_WAIT=0 sh "$GUARD" once

echo "PASS: PassWall guard idempotency, manual-rule preservation, bounded fail-closed checks"
