#!/bin/sh
# wlan-board-guard — Nexus 5X QCA6174 board.bin check/restore guard.
#
# Before every ath10k_pci load: read the phone's own calibration
# (vendor partition /dev/disk/by-partlabel/vendor, ext4 ro,noload,
# firmware/bdwlan30.bin), verify it against the pinned size and SHA-256
# stored in a root-owned on-device config, and atomically restore
# /usr/lib/firmware/ath10k/QCA6174/hw3.0/board.bin when it differs.
#
# Hard rules implemented here (see guard/README.md for the full design):
#   - vendor partition is only ever mounted read-only with noload, at the
#     guard's own mountpoint; foreign mounts are reused (ro) or refuse the
#     run (rw) and are never mounted/umounted/remounted by the guard;
#   - the pinned size/hash live only in the root-owned config; they are
#     never hardcoded in this script and never printed to any log;
#   - install is a same-directory temp copy + verify + rename; the temp
#     copy and the installed file are both re-verified against the pin;
#   - every verification error is fail-closed: non-zero exit, no load,
#     existing board.bin never deleted;
#   - guard runs hold an flock; no systemctl/udevadm settle anywhere.
#
# Modes:
#   sync   verify + restore if different (root required)
#   check  read-only verification, no changes
#   load   sync, then exec the real module load applying the module-tree
#          rules (standard /lib/modules first, /run/bt only as fallback)
set -u

PATH=/usr/sbin:/usr/bin:/sbin:/bin
export PATH

MODULE=ath10k_pci
BOARD_REL=firmware/bdwlan30.bin

log() { printf '[wlan-board-guard] %s\n' "$*" >&2; }
die() { code=$1; shift; log "FAIL($code): $*"; exit "$code"; }

MODE=${1:-}
[ "$MODE" = sync ] || [ "$MODE" = check ] || [ "$MODE" = load ] || {
	log "usage: wlan-board-guard {sync|check|load}"
	exit 2
}
shift 2>/dev/null || true

CONF=${GUARD_SYS_CONFIG:-/etc/nexus-wifi-board-guard.conf}
SRC_LINK=${GUARD_SYS_SRC:-/dev/disk/by-partlabel/vendor}
DST=${GUARD_SYS_DST:-/usr/lib/firmware/ath10k/QCA6174/hw3.0/board.bin}
LOCK=${GUARD_SYS_LOCK:-/run/lock/nexus-wifi-board-guard.lock}
MNT=${GUARD_SYS_MNT:-/run/nexus-vendor-ro}
MOUNTINFO=${GUARD_SYS_MOUNTINFO:-/proc/self/mountinfo}

# Test seams (offline fake-root tests only; never set these in production).
LIBROOT=${GUARD_SYS_LIBROOT:-/lib/modules}
RUNROOT=${GUARD_SYS_RUNROOT:-/run/bt}

CONF_SHA=
CONF_SIZE=
CONF_ROOTS=
CONF_ALLOW=
FWROOTS=
ALLOW=
SRCDEV=
DEVNO=
SRC_MOUNTED=0
SRC_FILE=
TMP_PATH=
UMOUNT_FAILED=0

cleanup_exit() {
	# Idempotent: only touches the guard's own mountpoint and temp file.
	[ "$SRC_MOUNTED" = 1 ] && close_source
	rm -f "$TMP_PATH" 2>/dev/null
	return 0
}
trap cleanup_exit EXIT

load_config() {
	[ -r "$CONF" ] || die 15 "config $CONF missing or unreadable (deployment step; see README)"
	CONF_SHA=$(sed -n 's/^GUARD_SOURCE_SHA256=//p' "$CONF" | head -n 1)
	CONF_SIZE=$(sed -n 's/^GUARD_SOURCE_SIZE=//p' "$CONF" | head -n 1)
	CONF_ROOTS=$(sed -n 's/^GUARD_SEARCH_ROOTS=//p' "$CONF" | head -n 1)
	CONF_ALLOW=$(sed -n 's/^GUARD_OVERRIDE_ALLOWLIST=//p' "$CONF" | head -n 1)
	case "$CONF_SHA" in
	'' | *[!0-9a-f]*) die 15 "GUARD_SOURCE_SHA256 missing or not lowercase hex in $CONF" ;;
	esac
	[ "${#CONF_SHA}" -eq 64 ] || die 15 "GUARD_SOURCE_SHA256 must be 64 hex chars"
	case "$CONF_SIZE" in
	'' | *[!0-9]*) die 15 "GUARD_SOURCE_SIZE missing or not numeric in $CONF" ;;
	esac
	[ "$CONF_SIZE" -gt 0 ] || die 15 "GUARD_SOURCE_SIZE must be positive"
	# Effective values: root-owned config wins, test env only fills defaults.
	FWROOTS=${CONF_ROOTS:-${GUARD_SYS_FWROOTS:-/usr/lib/firmware /lib/firmware /run/bt-fw}}
	ALLOW=${CONF_ALLOW:-${GUARD_SYS_ALLOW:-}}
}

resolve_device() {
	[ -e "$SRC_LINK" ] || die 10 "vendor device link $SRC_LINK absent (device not ready; fail-closed)"
	SRCDEV=$(readlink -f "$SRC_LINK" 2>/dev/null) || die 10 "cannot resolve $SRC_LINK"
	# GUARD_SYS_DEVNO is a test seam only; production must take the stat path.
	if [ -n "${GUARD_SYS_DEVNO:-}" ]; then
		DEVNO=$GUARD_SYS_DEVNO
		return 0
	fi
	[ -b "$SRCDEV" ] || die 10 "$SRCDEV is not a block device"
	hex=$(stat -c '%t:%T' "$SRCDEV" 2>/dev/null) || die 10 "cannot stat $SRCDEV"
	DEVNO="$((0x${hex%%:*})):$((0x${hex##*:}))"
}

# Print "mountpoint<TAB>source<TAB>options" for every mount of DEVNO.
mounts_for_device() {
	awk -v dev="$DEVNO" '
		$3 == dev {
			mp = $5; opts = $6; src = ""
			for (i = 1; i <= NF; i++) if ($i == "-") { src = $(i + 2); break }
			printf "%s\t%s\t%s\n", mp, src, opts
		}' "$MOUNTINFO"
}

opt_has() { # $1=option $2=comma list
	case ",$2," in
	*",$1,"*) return 0 ;;
	*) return 1 ;;
	esac
}

open_source() {
	ours=0
	use=
	foreign_rw=
	matches=$(mounts_for_device)
	while IFS="	" read -r mp src opts; do
		[ -n "$mp" ] || continue
		if [ "$mp" = "$MNT" ]; then
			ours=1
			use=$mp
		elif opt_has ro "$opts"; then
			# foreign read-only mount of the same device: safe to read through
			[ -n "$use" ] || use=$mp
		else
			foreign_rw=$mp
		fi
	done <<EOF_MLIST
$matches
EOF_MLIST
	if [ -n "$foreign_rw" ]; then
		die 19 "vendor device already mounted read-write at $foreign_rw; existing mount left untouched, refusing"
	fi
	if [ -z "$use" ]; then
		mkdir -p "$MNT" || die 18 "cannot create mountpoint $MNT"
		chmod 700 "$MNT" 2>/dev/null || true
		mount -t ext4 -o ro,noload "$SRCDEV" "$MNT" || die 10 "mount -t ext4 -o ro,noload $SRCDEV failed; refusing to continue"
		ok=
		matches=$(mounts_for_device)
		while IFS="	" read -r mp src opts; do
			if [ "$mp" = "$MNT" ] && opt_has ro "$opts"; then ok=1; fi
		done <<EOF_MCHECK
$matches
EOF_MCHECK
		if [ -z "$ok" ]; then
			umount "$MNT" 2>/dev/null
			die 17 "$MNT mounted but not confirmed read-only; refusing"
		fi
		ours=1
		use=$MNT
	fi
	SRC_MOUNTED=$ours
	SRC_FILE=$use/$BOARD_REL
}

close_source() {
	[ "$SRC_MOUNTED" = 1 ] || return 0
	SRC_MOUNTED=0
	confirmed=
	matches=$(mounts_for_device)
	while IFS="	" read -r mp src opts; do
		[ "$mp" = "$MNT" ] && confirmed=1
	done <<EOF_MCLOSE
$matches
EOF_MCLOSE
	if [ -z "$confirmed" ]; then
		log "WARN: $MNT no longer present in mountinfo; skipping umount"
		return 0
	fi
	if umount "$MNT" 2>/dev/null; then
		log "vendor partition unmounted from $MNT"
	else
		log "ERROR: umount $MNT failed; ro,noload mount left in place (rerun will reuse it)"
		UMOUNT_FAILED=1
	fi
	return 0
}

fsize() { wc -c <"$1" | tr -d ' \t'; }
fsha() { sha256sum "$1" 2>/dev/null | sed 's/[^0-9a-fA-F].*$//'; }

verify_pinned() { # $1=file $2=label (never logs content or hashes)
	f=$1
	lbl=$2
	sz=$(fsize "$f")
	[ "$sz" = "$CONF_SIZE" ] || die 11 "$lbl size $sz != pinned $CONF_SIZE"
	h=$(fsha "$f")
	[ "$h" = "$CONF_SHA" ] || die 12 "$lbl is not the pinned vendor board data (hash mismatch)"
}

check_overrides() {
	for r in $FWROOTS; do
		[ -d "$r" ] || continue
		for pat in board-pci-*.bin pre-cal-pci-*.bin cal-pci-*.bin; do
			for f in "$r"/ath10k/*/"$pat"; do
				[ -e "$f" ] || continue
				b=$(basename "$f")
				allowed=
				for a in $ALLOW; do
					[ "$a" = "$b" ] && {
						allowed=1
						break
					}
				done
				if [ -n "$allowed" ]; then
					log "override present but allowlisted: $f"
				else
					die 13 "unexpected per-address override firmware present: $f (it would take priority over board.bin); fail-closed"
				fi
			done
		done
	done
}

dst_state() {
	if [ -L "$DST" ]; then
		die 14 "$DST is a symlink; refusing to manage it"
	elif [ -d "$DST" ]; then
		die 14 "$DST is a directory; refusing"
	elif [ -f "$DST" ]; then
		sz=$(fsize "$DST")
		h=$(fsha "$DST")
		if [ "$sz" = "$CONF_SIZE" ] && [ "$h" = "$CONF_SHA" ]; then
			printf OK
		else
			printf DIFFERENT
		fi
	else
		printf MISSING
	fi
}

restore_board() {
	dir=$(dirname "$DST")
	mkdir -p "$dir" || die 14 "cannot create $dir"
	tmp=$dir/.board.bin.guard.$$.tmp
	TMP_PATH=$tmp
	cp "$SRC_FILE" "$tmp" || die 14 "copying vendor board data to temp file failed"
	sync -f "$tmp" 2>/dev/null || sync 2>/dev/null || true
	verify_pinned "$tmp" "temp copy"
	chmod 0644 "$tmp" 2>/dev/null || true
	mv -f "$tmp" "$DST" || die 14 "atomic rename into $DST failed"
	TMP_PATH=
	sync -f "$DST" 2>/dev/null || true
	verify_pinned "$DST" "installed board.bin"
	log "restored board.bin (atomic replace) from vendor partition"
}

do_sync_all() {
	resolve_device
	check_overrides
	open_source
	verify_pinned "$SRC_FILE" "vendor source"
	st=$(dst_state)
	if [ "$st" = OK ]; then
		log "board.bin already matches the pinned vendor data; no copy needed"
	else
		restore_board
	fi
	close_source
}

tree_has_core() {
	[ -r "$1" ] && grep -q 'ath10k/ath10k_core\.ko' "$1"
}

do_load() {
	# 1) guard first: any failure here exits non-zero, so no load happens.
	do_sync_all
	# 2) choose the effective module tree for the RUNNING release.
	#    kmod does not pass the caller's -d/-S into install commands
	#    (field-verified), so the tree is re-derived here:
	#    standard /lib/modules wins when it has this release's ath10k;
	#    /run/bt is used only when the standard tree has no ath10k for it.
	rel=$(uname -r)
	case "$rel" in
	'' | *[!0-9A-Za-z._-]*) die 20 "unsafe release string from uname -r" ;;
	esac
	# Forward module parameters; drop a leading literal module name that the
	# install command may receive. Unquoted expansion: parameters containing
	# whitespace are not supported (documented boundary).
	forward=
	first=1
	for a in "$@"; do
		if [ "$first" = 1 ] && [ "$a" = "$MODULE" ]; then
			first=0
			continue
		fi
		first=0
		forward="$forward $a"
	done
	if tree_has_core "$LIBROOT/$rel/modules.dep"; then
		log "module tree: standard /lib/modules/$rel"
		set -- -S "$rel"
	elif tree_has_core "$RUNROOT/lib/modules/$rel/modules.dep"; then
		log "module tree: fallback $RUNROOT/lib/modules/$rel"
		set -- -d "$RUNROOT" -S "$rel"
	else
		die 20 "no ath10k modules for running release $rel in $LIBROOT or $RUNROOT/lib/modules; refusing to load"
	fi
	log "handing over to modprobe --ignore-install $MODULE"
	exec modprobe "$@" --ignore-install "$MODULE" $forward
}

load_config
case "$MODE" in
check)
	resolve_device
	open_source
	verify_pinned "$SRC_FILE" "vendor source"
	close_source
	check_overrides
	st=$(dst_state)
	if [ "$st" = OK ]; then
		log "check OK: vendor source pinned and board.bin current"
		exit 0
	fi
	log "check: board.bin state=$st; run 'wlan-board-guard sync' as root to restore"
	exit 12
	;;
sync)
	[ "$(id -u)" = 0 ] || die 21 "mode sync requires root"
	exec 9>"$LOCK" || die 16 "cannot open lock file $LOCK"
	flock -w 30 9 || die 16 "guard lock held by another run (>30s)"
	do_sync_all
	[ "$UMOUNT_FAILED" = 1 ] && die 22 "sync finished but umount failed"
	exit 0
	;;
load)
	[ "$(id -u)" = 0 ] || die 21 "mode load requires root"
	exec 9>"$LOCK" || die 16 "cannot open lock file $LOCK"
	flock -w 30 9 || die 16 "guard lock held by another run (>30s)"
	do_load
	;;
esac
