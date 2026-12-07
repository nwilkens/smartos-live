#
# This file and its contents are supplied under the terms of the
# Common Development and Distribution License ("CDDL"), version 1.0.
# You may only use this file in accordance with the terms of version
# 1.0 of the CDDL.
#
# A full copy of the text of the CDDL should have accompanied this
# source.  A copy of the CDDL is also available via the Internet at
# http://www.illumos.org/license/CDDL.
#

#
# Copyright 2019 Joyent, Inc.
# Copyright 2026 Edgecast Cloud LLC.
#

BASE =		$(CURDIR)

include Makefile.defs

#
# ROOT is used only when building and running the below tools.
#
ROOT =		$(BASE)/..
JSSTYLE =	$(ROOT)/tools/jsstyle/jsstyle
JSLINT =	$(ROOT)/tools/javascriptlint/build/install/jsl

#
# Tool options
#
JSSTYLE_OPTS = -o indent=4,strict-indent=1,doxygen,unparenthesized-return=0,continuation-at-front=1,leading-right-paren-ok=1

JSSTYLE_OLDSKOOL_OPTS =

#
# Installation configuration.  Note that DESTDIR in particular is also
# assumed to contain various build tools, headers, libraries, and other
# artifacts of the platform build from which we incorporate runtime
# dependency information.  The default DESTDIR is for standalone builds
# only (i.e., without the rest of the platform) and is unlikely to work
# without extra effort; it is overridden when make is invoked in this
# subdirectory.
#
# This should be an absolute path, or building $(SUBDIRS) will fail
DESTDIR =		$(realpath ../proto)

#
# DESTNAME is used for the manifest target.  We set it to something
# obvious here so that if it's not set, the manifest target doesn't do
# bad things.
#
DESTNAME =	live.manifest

SMARTDCBINDIR =	$(DESTDIR)/smartdc/bin
SMARTDCLIBDIR =	$(DESTDIR)/smartdc/lib

#
# Per-target variable definitions go here.  See Makefile.defs and the targets
# below and in Makefile.targ to see what's useful to append to or override.
# If you need to create your own target anyway, you can either modify
# variables here or incorporate your changes directly into the target; we
# prefer modifying the generic variable to the extent that the change fits
# naturally with an existing one so that we can pick up general changes in
# Makefile.defs even for custom targets.
#
bootparams :	LIBS +=		-ldevinfo
bootparams :	WARN_FLAGS +=	-Wno-unused
fswatcher :	CPPFLAGS +=	-D_REENTRANT
fswatcher :	LIBS +=		-lthread -lnvpair -lavl
zfs_recv :	LIBS +=		-lsocket
zfs_send :	LIBS +=		-lsocket
vmbundle :	CPPFLAGS +=	-D_LARGEFILE_SOURCE -D_FILE_OFFSET_BITS=64
sysevent :	LIBS +=		-lnvpair -lsysevent
sysinfo_mod.so : CPPFLAGS +=	-D_REENTRANT
sysinfo_mod.so : CFLAGS +=	-fpic -Wno-unused-parameter $(DEBUG_FLAGS)
sysinfo_mod.so : LDFLAGS +=	-shared -Wl,-ztext

SYSINFO_MOD_DIR = $(DESTDIR)/usr/lib/sysevent/modules

# These files will get run through jsstyle and jslint on 'make check'
JS_CHECK_TARGETS=\
	vm/node_modules/diff.js \
	vm/node_modules/dladm.js \
	vm/node_modules/expander.js \
	vm/node_modules/fswatcher.js \
	vm/node_modules/hrtime.js \
	vm/node_modules/ip.js \
	vm/node_modules/nic.js \
	vm/node_modules/proptable.js \
	vm/node_modules/utils.js \
	vm/node_modules/VM.js \
	vm/node_modules/qmp.js \
	vm/node_modules/queue.js \
	vm/node_modules/openonerrlogger.js \
	vm/node_modules/vmload/*.js \
	vm/node_modules/vminfod/*.js \
	vm/node_modules/sysevent-stream.js \
	vm/node_modules/zonecfg.js \
	vm/node_modules/zoneevent.js

# "json.js" and the other standalone scripts (disklayout/mkzpool/filewait/
# zoneevent/ntp_config) are now native Rust tools; nothing left to lint here.
JS_CHECK_OLDSKOOL_TARGETS =

# These files will get run through cstyle on 'make check'
C_CHECK_TARGETS=\
	bootparams.c \
	cryptpass.c \
	disk_size.c \
	fswatcher.c \
	measure_terminal.c \
	nomknod.c \
	smartdc/bin/qemu-exec.c \
	removable_disk.c \
	vmunbundle.c \
	zfs_recv.c \
	zfs_send.c \
	smartdc/lib/sdc-on-tty.c \
	sysinfo_mod.c \
	sysevent.c

#
# Rules for building the nomknod related shared object.
#
NOMKNOD_SRC =		nomknod.c
NOMKNOD_SO =		nomknod.so
NOMKNOD_32 =		$(NOMKNOD_SO).32
NOMKNOD_64 =		$(NOMKNOD_SO).64

NOMKNOD_FLAGS =		-nostdlib $(PIC_FLAGS) $(SHARED_FLAGS) \
			-Wno-unused-parameter

$(NOMKNOD_32) :		CFLAGS += $(NOMKNOD_FLAGS)
$(NOMKNOD_64) :		CFLAGS += $(NOMKNOD_FLAGS)
NOMKNOD_ROOT =		$(DESTDIR)/usr/img/lib
ifeq ($(TARGET_MACH),aarch64)
# 64-bit only, in the primary directory, with lib/64 pointing at it.
NOMKNOD_TARGS =		$(NOMKNOD_64)
NOMKNOD_ROOT64 =	$(NOMKNOD_ROOT)
NOMKNOD_LINK64 =	.
else
NOMKNOD_TARGS =		$(NOMKNOD_32) $(NOMKNOD_64)
NOMKNOD_ROOT64 =	$(DESTDIR)/usr/img/lib/amd64
NOMKNOD_LINK64 =	$(NOMKNOD_ROOT64)
endif

CLEANFILES +=		$(NOMKNOD_TARGS)

BUILT_TARGETS = \
	bootparams \
	disklist \
	disk_size \
	fssstat \
	fswatcher \
	piadm \
	removable_disk \
	sysevent \
	sysinfo_mod.so \
	vmunbundle \
	zfs_recv \
	zfs_send \
	zonememstat \
	zonemon

USRBIN_TARGETS = \
	bootparams \
	disklist \
	disk_size \
	nictagadm \
	removable_disk \
	sysinfo

TARGETS = $(BUILT_TARGETS) \
	$(NOMKNOD_TARGS) \
	$(USRBIN_TARGETS)

BUILT_USR_LIB_TARGETS = \
	cryptpass \
	measure_terminal

USR_LIB_TARGETS = $(BUILT_USR_LIB_TARGETS)

BUILT_SMARTDC_TARGETS = \
	smartdc/bin/sdc-factoryreset \
	smartdc/bin/sdc-lastcomm \
	smartdc/bin/sdc-zfs-io-throttle \
	smartdc/bin/pkgsrc-setup \
	smartdc/bin/qemu-exec

ifeq ($(TARGET_MACH),aarch64)
BUILT_SMARTDC_TARGETS += smartdc/bin/cloud-image-import
endif

SMARTDC_TARGETS = $(BUILT_SMARTDC_TARGETS)

BUILT_SMARTDC_LIB_TARGETS = \
	smartdc/lib/sdc-on-tty

SMARTDC_LIB_TARGETS = \
	$(BUILT_SMARTDC_LIB_TARGETS) \
	smartdc/lib/smartos_prompt_config.sh \
	smartdc/lib/smartos_ramdisk_setup

LIBSDC_TARGETS = \
	lib/sdc/config.sh \
	lib/sdc/network.sh \
	lib/sdc/usb-key.sh \
	lib/sdc/zone.sh

ETC_TARGETS = \
	etc/dhcp/eventhook \
	etc/nodename \
	etc/rtc_config \
	etc/ssh/sshd_config

ETC_COPYRIGHT_TARGET = etc/notices/COPYRIGHT

# The bhyve firmware images are x86 code.
ifeq ($(TARGET_MACH),aarch64)
BHYVE_TARGETS = \
	bhyve/README
else
BHYVE_TARGETS = \
	bhyve/uefi-csm-rom.bin \
	bhyve/uefi-rom.bin \
	bhyve/README
endif

CLEANFILES += $(NOMKNOD_TARGS) $(BUILT_TARGETS) \
    $(BUILT_SMARTDC_TARGETS) $(BUILT_SMARTDC_LIB_TARGETS)

#
# Subdirectory management
#
SUBDIRS = dockerinit routeinfo lx_hook_postnet

all : TARGET = all
clean : TARGET = clean
install : TARGET = install
check : TARGET = check

all: $(TARGETS) $(USR_LIB_TARGETS) $(SMARTDC_TARGETS) \
    $(SMARTDC_LIB_TARGETS) $(LIBSDC_TARGETS) $(ETC_TARGETS) \
    $(SUBDIRS) $(BHYVE_TARGETS) $(ETC_COPYRIGHT_TARGET) rust


$(SUBDIRS): FRC
	@cd $@; pwd; $(MAKE) $(TARGET)

#
# Native Rust PI tools. `gmake -C rust all` drives cargo (offline, against
# the committed vendor/ tree); the install target copies the resulting
# binaries out of $(RUST_RELEASE_DIR).
#
.PHONY: rust rust_check rust_clean
RUST_DEFS = \
	CARGO=$(CARGO) \
	CARGO_TARGET=$(CARGO_TARGET) \
	$(if $(RUSTC),RUSTC=$(RUSTC)) \
	NATIVE_CC=$(NATIVE_CC) \
	AARCH64_CROSS=$(AARCH64_CROSS) \
	AARCH64_TRIPLE=$(AARCH64_TRIPLE) \
	AARCH64_SYSROOT=$(AARCH64_SYSROOT) \
	DESTDIR=$(DESTDIR)

rust: FRC
	$(MAKE) -C rust $(RUST_DEFS) all

rust_check: FRC
	$(MAKE) -C rust check

rust_clean: FRC
	$(MAKE) -C rust clean

install: all $(SUBDIRS)
	echo "7.0" >$(DESTDIR)/.smartdc_version
	mkdir -p $(DESTDIR)/var/db/imgadm $(DESTDIR)/var/fw
	mkdir -p $(DESTDIR)/var/log/sdc/upload $(DESTDIR)/var/log/vm
	mkdir -p $(DESTDIR)/usr/bin
	cp -p $(USRBIN_TARGETS) $(DESTDIR)/usr/bin
	# Rust replaces the Node json/disklayout/mkzpool tools in /usr/bin.
	# (sysinfo stays a shell script; it calls the now-Rust /usr/bin/json.)
	for tool in json disklayout mkzpool; do \
		cp -f $(RUST_RELEASE_DIR)/$$tool $(DESTDIR)/usr/bin/$$tool; \
		chmod 0555 $(DESTDIR)/usr/bin/$$tool; \
	done
	mkdir -p $(DESTDIR)/usr/sbin
	cp -p fssstat piadm sysevent zonememstat zonemon $(DESTDIR)/usr/sbin
	cp -p $(USR_LIB_TARGETS) $(DESTDIR)/usr/lib
	mkdir -p $(DESTDIR)/smartdc/bin
	cp -p $(SMARTDC_TARGETS) $(DESTDIR)/smartdc/bin
	mkdir -p $(DESTDIR)/lib/sdc
	cp -p $(LIBSDC_TARGETS) $(DESTDIR)/lib/sdc/
	mkdir -p $(DESTDIR)/smartdc/lib
	cp -p $(SMARTDC_LIB_TARGETS) $(DESTDIR)/smartdc/lib
	# Rust replaces the Node ntp_config tool.
	cp -f $(RUST_RELEASE_DIR)/ntp_config $(DESTDIR)/smartdc/lib/ntp_config
	chmod 0555 $(DESTDIR)/smartdc/lib/ntp_config
	mkdir -p $(DESTDIR)/etc/ssh $(DESTDIR)/etc/notices $(DESTDIR)/etc/dhcp
	for file in $(ETC_TARGETS); do \
		cp -r $$file $(DESTDIR)/$$file; \
	done
	# /usr/vm
	rm -rf $(DESTDIR)/usr/vm
	cp -PR vm $(DESTDIR)/usr/
	mkdir -m 0755 -p $(DESTDIR)/usr/vm/node_modules
	# others
	cp fswatcher $(DESTDIR)/usr/vm/sbin/fswatcher
	cp dockerinit/build/dockerinit $(DESTDIR)/usr/vm/sbin/dockerinit
	cp dockerinit/build/dockerexec $(DESTDIR)/usr/vm/sbin/dockerexec
	cp -f $(RUST_RELEASE_DIR)/zoneevent $(DESTDIR)/usr/vm/sbin/zoneevent
	chmod 0555 $(DESTDIR)/usr/vm/sbin/zoneevent
	cp zfs_send $(DESTDIR)/usr/vm/sbin/zfs_send
	cp zfs_recv $(DESTDIR)/usr/vm/sbin/zfs_recv
	cp vmunbundle $(DESTDIR)/usr/vm/sbin/vmunbundle
	cp -f $(RUST_RELEASE_DIR)/filewait $(DESTDIR)/usr/vm/sbin/filewait
	chmod 0555 $(DESTDIR)/usr/vm/sbin/filewait
	mkdir -p $(DESTDIR)/lib/svc/manifest/system
	cp vm/smf/system-vmadmd.xml \
	    $(DESTDIR)/lib/svc/manifest/system/system-vmadmd.xml
	cp vm/smf/system-metadata.xml \
	    $(DESTDIR)/lib/svc/manifest/system/system-metadata.xml
	cp vm/smf/system-vminfod.xml \
	    $(DESTDIR)/lib/svc/manifest/system/system-vminfod.xml
	# Rust replaces the Node vm/sbin tools; the .js sources are gone.
	for tool in vmadm vmadmd vminfo vminfod metadata add-userscript; do \
		cp -f $(RUST_RELEASE_DIR)/$$tool $(DESTDIR)/usr/vm/sbin/$$tool; \
		chmod 0555 $(DESTDIR)/usr/vm/sbin/$$tool; \
	done
	mkdir -p $(DESTDIR)/usr/bin
	cp -f $(RUST_RELEASE_DIR)/bunyan $(DESTDIR)/usr/bin/bunyan
	chmod 0555 $(DESTDIR)/usr/bin/bunyan
	rm -rf $(DESTDIR)/usr/img
	mkdir -m 0755 -p $(DESTDIR)/usr/img
	cp img/README.md $(DESTDIR)/usr/img/README.md
	cp img/package.json $(DESTDIR)/usr/img/package.json
	cp -PR img/etc $(DESTDIR)/usr/img/
	cp -PR img/sbin $(DESTDIR)/usr/img/
	# imgadm is now Rust; only the non-node test helper scripts ship.
	mkdir -p $(DESTDIR)/usr/img/test
	cp img/test/mk-custom-image img/test/try-custom-image \
	    $(DESTDIR)/usr/img/test/
	cp -f $(RUST_RELEASE_DIR)/imgadm $(DESTDIR)/usr/img/sbin/imgadm
	chmod 0555 $(DESTDIR)/usr/img/sbin/imgadm
	rm -rf $(DESTDIR)/usr/fw
	mkdir -m 0755 -p $(DESTDIR)/usr/fw
	cp -PR fw/etc $(DESTDIR)/usr/fw/
	# fwadm is now Rust; the old Node fw test suite no longer ships.
	cp -PR fw/sbin $(DESTDIR)/usr/fw/
	cp -f $(RUST_RELEASE_DIR)/fwadm $(DESTDIR)/usr/fw/sbin/fwadm
	chmod 0555 $(DESTDIR)/usr/fw/sbin/fwadm
	mkdir -m 0755 -p $(DESTDIR)/usr/lib/sdc
	# Rust replaces the Node net-boot-config tool (same install path).
	cp -f $(RUST_RELEASE_DIR)/net-boot-config $(DESTDIR)/usr/lib/sdc/net-boot-config
	chmod 0555 $(DESTDIR)/usr/lib/sdc/net-boot-config
	cd routeinfo && $(MAKE) install
	cd lx_hook_postnet && $(MAKE) install
	mkdir -p $(SYSINFO_MOD_DIR)
	rm -f $(SYSINFO_MOD_DIR)/sysinfo_mod.so
	/usr/sbin/install -f $(SYSINFO_MOD_DIR) -m 0555 sysinfo_mod.so
	mkdir -p $(NOMKNOD_ROOT) $(NOMKNOD_ROOT64)
	rm -f $(DESTDIR)/usr/img/lib/64
	ln -s $(NOMKNOD_LINK64) $(NOMKNOD_ROOT)/64
	rm -f $(NOMKNOD_ROOT)/$(NOMKNOD_SO) $(NOMKNOD_ROOT64)/$(NOMKNOD_SO)
	if [[ -f $(NOMKNOD_32) ]]; then \
		/usr/sbin/install -f $(NOMKNOD_ROOT) -m 0555 $(NOMKNOD_32) && \
		mv $(NOMKNOD_ROOT)/$(NOMKNOD_32) $(NOMKNOD_ROOT)/$(NOMKNOD_SO); \
	fi
	/usr/sbin/install -f $(NOMKNOD_ROOT64) -m 0555 $(NOMKNOD_64)
	mv $(NOMKNOD_ROOT64)/$(NOMKNOD_64) $(NOMKNOD_ROOT64)/$(NOMKNOD_SO)
	mkdir -p $(DESTDIR)/usr/share/bhyve
	cp $(BHYVE_TARGETS) $(DESTDIR)/usr/share/bhyve
ifeq ($(TARGET_MACH),aarch64)
	cp -f $(AARCH64_BHYVE_ROM) $(DESTDIR)/usr/share/bhyve/uboot-rom.bin
	cp -f $(AARCH64_BHYVE_UEFI_ROM) $(DESTDIR)/usr/share/bhyve/uefi-rom.bin
endif
	sed -e "s/%%YEAR%%/$$(date +%Y)/1" $(ETC_COPYRIGHT_TARGET) \
		> $(DESTDIR)/$(ETC_COPYRIGHT_TARGET)

check: $(JSLINT) $(SUBDIRS)
	@echo "==> Running cstyle..."
	@# cstyle doesn't echo as it goes so we add an echo to each line below
	@(for file in $(C_CHECK_TARGETS); do \
		echo $(BASE)/$$file; \
		$(CSTYLE) $$file; \
		[[ $$? == "0" ]] || exit 1; \
	done)
	@printf "\nC files ok!\n"
	@printf "\n==> Running JavaScriptLint...\n"
	@$(JSLINT) --nologo --conf=$(ROOT)/tools/jsl.node.conf \
	    $(JS_CHECK_TARGETS) $(JS_CHECK_OLDSKOOL_TARGETS)
	@printf "\n==> Running jsstyle...\n"
	@# jsstyle doesn't echo as it goes so we add an echo to each line below
	(for file in $(JS_CHECK_TARGETS); do \
		echo $(BASE)/$$file; \
		$(JSSTYLE) $(JSSTYLE_OPTS) $$file; \
		[[ $$? == "0" ]] || exit 1; \
	done)
	(for file in $(JS_CHECK_OLDSKOOL_TARGETS); do \
		echo $(BASE)/$$file; \
		$(JSSTYLE) $(JSSTYLE_OLDSKOOL_OPTS) $$file; \
		[[ $$? == "0" ]] || exit 1; \
	done)
	@$(MAKE) -C fw check
	@printf "\nJS style ok!\n"
	@$(MAKE) rust_check

.PHONY: manifest
manifest:
	cp manifest ./$(DESTNAME).tmp
ifeq ($(TARGET_MACH),aarch64)
	grep -v '^#' manifest.aarch64 >> ./$(DESTNAME).tmp
endif
	echo "# fw rule examples are autogenerated by smartos-live/src/Makefile" \
	    >> ./$(DESTNAME).tmp
	(cd fw/etc && git ls-files examples) \
	    | sed -e 's|^|f usr/fw/etc/|' -e 's|$$| 0444 root bin|' \
	    >> ./$(DESTNAME).tmp
	mv ./$(DESTNAME).tmp $(DESTDIR)/$(DESTNAME)

$(JSLINT):
	(cd $(ROOT); $(MAKE) jsl)

clean: $(SUBDIRS) rust_clean
	-rm -f $(CLEANFILES) *.o

include Makefile.targ

#
# Custom rules for building our various real targets follow.  Generic rules
# belong in Makefile.targ.
#
$(NOMKNOD_32):	$(NOMKNOD_SRC)
	$(LINK32.c) $^

$(NOMKNOD_64):	$(NOMKNOD_SRC)
	$(LINK64.c) $^

FRC:
