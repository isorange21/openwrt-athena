#!/bin/bash
# SPDX-License-Identifier: MIT
# Copyright (C) 2026 VIKINGYFY

set -euo pipefail

# honk builds with rustup-pinned toolchains (stable in rust-toolchain.toml,
# nightly for the eBPF object in crates/honk-ebpf/rust-toolchain.toml) and
# needs the aarch64-unknown-linux-musl target plus the prebuilt bpf-linker
# on PATH; its build.sh expects the workflow to prepare all of that
# (run 52696715149 failed with E0463 "can't find crate for core" because
# the musl target was never installed). Channels and the bpf-linker
# version/checksum are read from the checked-out honk sources so they
# track the pinned upstream tag.
prepare_honk_rust() {
	local honk_src="$PWD/package/honk/src"
	[ -d "$honk_src" ] || { echo "honk sources missing at $honk_src" >&2; return 1; }

	local rustup_bin
	rustup_bin=$(command -v rustup || true)
	if [ -z "$rustup_bin" ]; then
		for candidate in "$HOME/.cargo/bin/rustup" /usr/bin/rustup; do
			if [ -x "$candidate" ]; then rustup_bin=$candidate; break; fi
		done
	fi
	[ -n "$rustup_bin" ] || { echo "rustup is missing from the GitHub runner" >&2; return 1; }
	PATH="$(dirname "$rustup_bin"):$PATH"
	export PATH

	local stable nightly
	stable=$(sed -n 's/^channel *= *"\([^"]*\)".*/\1/p' "$honk_src/rust-toolchain.toml" | head -n1)
	nightly=$(sed -n 's/^channel *= *"\([^"]*\)".*/\1/p' "$honk_src/crates/honk-ebpf/rust-toolchain.toml" | head -n1)
	[ -n "$stable" ] && [ -n "$nightly" ] || { echo "cannot read honk pinned toolchains" >&2; return 1; }
	echo "honk toolchains: stable=$stable nightly=$nightly"

	rustup toolchain install "$stable" --profile minimal \
		--component rustfmt,clippy \
		--target aarch64-unknown-linux-musl
	rustup toolchain install "$nightly" --profile minimal \
		--component rust-src,llvm-tools
	rustup target list --toolchain "$stable" --installed | grep -Fxq aarch64-unknown-linux-musl

	# Prebuilt bpf-linker, version + checksum pinned in honk's pins.env
	local pins="$honk_src/.github/ci/pins.env" bpf_version bpf_sha256
	bpf_version=$(sed -n 's/^BPF_LINKER_VERSION=//p' "$pins" | head -n1)
	bpf_sha256=$(sed -n 's/^BPF_LINKER_SHA256=//p' "$pins" | head -n1)
	[ -n "$bpf_version" ] && [ -n "$bpf_sha256" ] || { echo "bpf-linker pin missing in $pins" >&2; return 1; }
	local archive="bpf-linker-x86_64-unknown-linux-musl.tar.zst"
	curl -fsSL -o "/tmp/$archive" \
		"https://github.com/aya-rs/bpf-linker/releases/download/v$bpf_version/$archive"
	echo "$bpf_sha256  /tmp/$archive" | sha256sum -c -
	mkdir -p "$HOME/.cargo/bin"
	tar --zstd -xf "/tmp/$archive" -C "$HOME/.cargo/bin"
	chmod +x "$HOME/.cargo/bin/bpf-linker"
	"$HOME/.cargo/bin/bpf-linker" --version
}

# Upstream removed the packages-feed Rust toolchain (immortalwrt/packages
# 3a9f8b5): the build system now ships its own (tools/rust +
# include/rust-values.mk, prebuilt by default). Only honk's rustup
# environment still needs preparing in that layout.
if [ ! -f "$PWD/feeds/packages/lang/rust/rust-values.mk" ] && [ -f "$PWD/include/rust-values.mk" ]; then
	echo "Build system provides its own Rust toolchain (tools/rust); preparing honk toolchains only."
	prepare_honk_rust
	exit 0
fi

RUST_FEED="$PWD/feeds/packages/lang/rust"
RUST_MAKEFILE="$RUST_FEED/Makefile"
SCRIPT_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
REPORT_DIR="${GITHUB_WORKSPACE:-$PWD}/build-reports"
mkdir -p "$REPORT_DIR"

# Ask the feed for its target triple so CI and OpenWrt use the same mapping.
RUST_TARGET=$(make --no-print-directory -s -f - TOPDIR="$PWD" ci-rust-target <<'MAKE'
include $(TOPDIR)/rules.mk
include $(TOPDIR)/feeds/packages/lang/rust/rust-values.mk
.PHONY: ci-rust-target
ci-rust-target:
	@printf '%s\n' '$(RUSTC_TARGET_ARCH)'
MAKE
)
RUSTUP_BIN=$(command -v rustup || true)
if [ -z "$RUSTUP_BIN" ]; then
	for candidate in "$HOME/.cargo/bin/rustup" /usr/bin/rustup; do
		if [ -x "$candidate" ]; then RUSTUP_BIN=$candidate; break; fi
	done
fi
if [ -z "$RUSTUP_BIN" ]; then
	echo "rustup is missing from the GitHub runner" >&2
	exit 1
fi
PATH="$(dirname "$RUSTUP_BIN"):$PATH"
export PATH
RUST_TOOLCHAIN=$(rustup show active-toolchain | awk '{print $1}')
printf 'Rust toolchain: %s\nRust target: %s\n' "$RUST_TOOLCHAIN" "$RUST_TARGET" | tee "$REPORT_DIR/rust-toolchain.txt"

rustup target add --toolchain "$RUST_TOOLCHAIN" "$RUST_TARGET"
RUST_ROOT=$(rustup run "$RUST_TOOLCHAIN" rustc --print sysroot)
test -d "$RUST_ROOT/lib/rustlib/$RUST_TARGET/lib"
for tool in cargo rustc rustdoc; do
	test -x "$RUST_ROOT/bin/$tool"
done

# Replace the source bootstrap before OpenWrt expands its host build rules.
{
	printf 'CI_RUST_ROOT:=%s\n' "$RUST_ROOT"
	cat "$SCRIPT_DIR/rust-prebuilt.mk"
} > "$RUST_FEED/ci-prebuilt.mk"
# shellcheck disable=SC2016 # Match the literal Make expression.
sed -i '/^include \.\/ci-prebuilt.mk$/d; /^$(eval $(call HostBuild))$/i include ./ci-prebuilt.mk' "$RUST_MAKEFILE"
grep -Fxq 'include ./ci-prebuilt.mk' "$RUST_MAKEFILE"

"$RUST_ROOT/bin/rustc" --version | tee -a "$REPORT_DIR/rust-toolchain.txt"
echo "Using runner Rust $RUST_TOOLCHAIN for $RUST_TARGET" | tee -a "$REPORT_DIR/rust-toolchain.txt"
sha256sum "$RUST_MAKEFILE" >> "$REPORT_DIR/rust-toolchain.txt"

prepare_honk_rust
