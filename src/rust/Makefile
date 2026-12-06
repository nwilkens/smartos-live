#
# This Source Code Form is subject to the terms of the Mozilla Public
# License, v. 2.0. If a copy of the MPL was not distributed with this
# file, You can obtain one at https://mozilla.org/MPL/2.0/.
#

# gmake wrapper that drives cargo for the platform build. The top-level
# smartos-live build invokes `gmake -C src/rust all`; the install step
# copies the resulting binaries out of $(RUST_RELEASE_DIR).

CARGO ?=		cargo
CARGO_TARGET ?=		x86_64-unknown-illumos
RUST_RELEASE_DIR =	target/$(CARGO_TARGET)/release
CARGO_ENV =

# Dependencies are pinned by Cargo.lock (--locked) and fetched from crates.io.
# vendor/ is not committed; for a fully offline build run `gmake vendor` and
# uncomment the vendored-sources redirect in .cargo/config.toml, then add
# --offline here.
CARGO_BUILD_FLAGS =	--release --target $(CARGO_TARGET) --locked

#
# aarch64-unknown-illumos is a tier 3 target with no prebuilt std, so std is
# built from rust-src; RUSTC_BOOTSTRAP lets a stable toolchain do that.  The
# cross gcc links against the platform proto first and the sysroot second;
# build scripts run on the host and are linked by its gcc.
#
# LLVM marks .eh_frame writable for Solaris-family triples other than
# x86_64, while gcc's crtbeginS.o and crtendS.o have it read-only, and ld
# will not merge the two when linking a shared object (boa_engine's cdylib).
# The linker is given copies of those two with a writable .eh_frame; their
# .eh_frame holds only the list terminator.
#
ifeq ($(CARGO_TARGET),aarch64-unknown-illumos)
AARCH64_CC =		$(AARCH64_CROSS)/bin/$(AARCH64_TRIPLE)-gcc
AARCH64_OBJCOPY =	$(AARCH64_CROSS)/bin/$(AARCH64_TRIPLE)-objcopy
CRT_DIR =		$(CURDIR)/target/crt-$(CARGO_TARGET)
CRT_OBJS =		$(CRT_DIR)/crtbeginS.o $(CRT_DIR)/crtendS.o
AARCH64_RUSTFLAGS =	-C link-arg=-B$(CRT_DIR)/ \
			-C link-arg=--sysroot=$(AARCH64_SYSROOT) \
			-C link-arg=-L$(DESTDIR)/lib \
			-C link-arg=-L$(DESTDIR)/usr/lib
CARGO_BUILD_FLAGS +=	-Zbuild-std=std,panic_abort
CARGO_ENV = \
	RUSTC="$(RUSTC)" \
	RUSTC_BOOTSTRAP=1 \
	CARGO_TARGET_X86_64_UNKNOWN_ILLUMOS_LINKER="$(NATIVE_CC)" \
	CC_x86_64_unknown_illumos="$(NATIVE_CC)" \
	CARGO_TARGET_AARCH64_UNKNOWN_ILLUMOS_LINKER="$(AARCH64_CC)" \
	CARGO_TARGET_AARCH64_UNKNOWN_ILLUMOS_RUSTFLAGS="$(AARCH64_RUSTFLAGS)" \
	CC_aarch64_unknown_illumos="$(AARCH64_CC)" \
	CFLAGS_aarch64_unknown_illumos="--sysroot=$(AARCH64_SYSROOT)" \
	AR_aarch64_unknown_illumos="$(AARCH64_CROSS)/bin/$(AARCH64_TRIPLE)-ar"

$(CRT_DIR)/%.o: $(AARCH64_CC)
	mkdir -p $(@D)
	$(AARCH64_OBJCOPY) \
	    --set-section-flags .eh_frame=contents,alloc,load,data \
	    $$($(AARCH64_CC) -print-file-name=$(@F)) $@
endif

.PHONY: all check test clean vendor

all: $(CRT_OBJS)
	$(CARGO_ENV) $(CARGO) build $(CARGO_BUILD_FLAGS)

# Lints + unit tests run on the host (default target) so they also work on
# a developer's non-illumos machine via the trait-backed fake host layer.
check:
	$(CARGO) clippy -- -D warnings
	$(CARGO) test

test:
	$(CARGO) test

clean:
	$(CARGO) clean

# Regenerate the offline dependency tree (not committed). After this, enable
# the vendored-sources redirect in .cargo/config.toml for `--offline` builds.
vendor:
	$(CARGO) vendor vendor
