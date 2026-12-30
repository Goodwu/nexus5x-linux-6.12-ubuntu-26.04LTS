#!/bin/bash
# Make src/linux-6.12.112-bullhead: the pristine kernel.org tarball plus
# patches/*.patch, as a throwaway git tree (src/linux-6.12.112 stays pristine).
# Re-running it resets the tree to the tarball and applies the series again.
set -euo pipefail
TOP=$(cd "$(dirname "$0")/.." && pwd)
VER=6.12.112
KERNEL_TARBALL=$TOP/downloads/linux-$VER.tar.xz
KERNEL_SHA256=164dc9d1f6c93c61a15e1f071c48379b467f2b17c469cce7223471968208ed03
printf '%s  %s\n' "$KERNEL_SHA256" "$KERNEL_TARBALL" | sha256sum -c -
TREE=$TOP/src/linux-$VER-bullhead
GIT=(git -C "$TREE" -c user.name=bullhead-linux -c user.email=bullhead-linux@localhost)

if [ ! -d "$TREE/.git" ]; then
	rm -rf "$TREE" "$TOP/src/linux-$VER-tmp"
	mkdir -p "$TOP/src/linux-$VER-tmp"
	tar xf "$KERNEL_TARBALL" -C "$TOP/src/linux-$VER-tmp"
	mv "$TOP/src/linux-$VER-tmp/linux-$VER" "$TREE"
	rmdir "$TOP/src/linux-$VER-tmp"
	"${GIT[@]}" init -q
	"${GIT[@]}" add -A
	env GIT_AUTHOR_DATE="2026-01-01T00:00:00Z" GIT_COMMITTER_DATE="2026-01-01T00:00:00Z" \
		"${GIT[@]}" commit -q -m "linux-$VER"
	"${GIT[@]}" tag base
fi

"${GIT[@]}" am --abort 2>/dev/null || true
"${GIT[@]}" reset -q --hard base
"${GIT[@]}" clean -qfd
# The bullhead board DTS are not part of the tarball history; install them
# into the tree (and into git) before patching so that patches touching
# tracked DTS files, e.g. 0036 (bullhead-usb.dtsi) and 0034, find their
# preimage. No filename collides with any tracked file at the base commit.
cp "$TOP"/dts/*.dts* "$TREE/arch/arm64/boot/dts/qcom/"
"${GIT[@]}" add -A
env GIT_AUTHOR_DATE="2026-01-01T00:00:00Z" GIT_COMMITTER_DATE="2026-01-01T00:00:00Z" \
	"${GIT[@]}" commit -q -m "bullhead dts"
# Apply formal patches in numeric order, then any local uncommitted
# diagnostic patches under patches/diag/ (independently numbered starting
# at 0001). Patches 0035-0037 are plain diff files without mail headers;
# `git am` cannot detect that format, so any header-less patch is wrapped
# in a minimal mbox first. The patch bytes stay verbatim; only the
# generated commit identity is synthetic.
AMD=$(mktemp -d)
trap 'rm -rf "$AMD"' EXIT
PATCH_LIST=()
for p in "$TOP"/patches/*.patch; do
	[ -e "$p" ] || continue
	PATCH_LIST+=("$p")
done
for p in "$TOP"/patches/diag/*.patch; do
	[ -e "$p" ] || continue
	PATCH_LIST+=("$p")
done
for p in "${PATCH_LIST[@]}"; do
	case "$(head -n 1 "$p")" in
	"From "*)
		mbox=$p
		;;
	*)
		stem=$(basename "$p" .patch); stem=${stem#*-}
		{
			echo "From bullhead-linux Thu Jan  1 00:00:00 1970"
			echo "From: bullhead-linux <bullhead-linux@localhost>"
			echo "Date: Thu, 1 Jan 1970 00:00:00 +0000"
			echo "Subject: [PATCH] $stem"
			echo
			cat "$p"
		} > "$AMD/${p##*/}"
		mbox=$AMD/${p##*/}
		;;
	esac
	env GIT_COMMITTER_DATE="2026-01-01T00:00:00Z" "${GIT[@]}" am -q "$mbox"
done
"${GIT[@]}" log --oneline base..HEAD
