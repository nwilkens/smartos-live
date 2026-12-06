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
# Copyright 2026 Edgecast Cloud LLC.
#

#
# Sourced by configure for "-a aarch64".  The aarch64 platform is cross
# built on an x86 illumos host.  These come from configure-build:
#
#	AARCH64_CROSS	prefix of the aarch64 cross toolchain (gcc, binutils,
#			dtc, cross perl)
#	AARCH64_SYSROOT	aarch64 sysroot holding the third-party headers and
#			libraries the illumos build links against
#	BRAICH_REPO	pkg(5) repository of OmniOS aarch64 ("braich")
#			packages; the platform's third-party userland is
#			taken from it instead of from illumos-extra
#	RUST_ROOT	Rust toolchain with the rust-src component
#	AARCH64_BHYVE_ROM
#			the bhyve boot ROM (U-Boot), shipped as
#			/usr/share/bhyve/uboot-rom.bin
#
# and optionally AARCH64_TRIPLE, NATIVE_GCC_ROOT, NATIVE_GCC_SHADOW_ROOT and
# AARCH64_MKIMAGE.
#

: ${AARCH64_TRIPLE:=aarch64-unknown-solaris2.11}

function aarch64_native_gcc
{
	local ver=$1

	if [[ -d /opt/gcc-$ver ]]; then
		echo /opt/gcc-$ver
	elif [[ -d /usr/gcc/$ver ]]; then
		echo /usr/gcc/$ver
	fi
}

function aarch64_check_host
{
	local v

	for v in AARCH64_CROSS AARCH64_SYSROOT BRAICH_REPO RUST_ROOT \
	    AARCH64_BHYVE_ROM; do
		[[ -n "${!v}" ]] || fatal "$v must be set in configure-build"
		# build.env holds these as make variables, unquoted.
		[[ "${!v}" != *[[:space:]]* ]] || \
		    fatal "$v must not contain white space"
	done

	[[ -x "$AARCH64_CROSS/bin/$AARCH64_TRIPLE-gcc" ]] || \
	    fatal "no $AARCH64_TRIPLE-gcc in $AARCH64_CROSS/bin"
	[[ -d "$AARCH64_SYSROOT/usr/include" ]] || \
	    fatal "$AARCH64_SYSROOT does not look like a sysroot"
	[[ -f "$BRAICH_REPO/pkg5.repository" ]] || \
	    fatal "$BRAICH_REPO is not a pkg(5) repository"
	[[ -f "$AARCH64_BHYVE_ROM" ]] || \
	    fatal "no bhyve boot ROM at $AARCH64_BHYVE_ROM"
	[[ -x "$RUST_ROOT/bin/cargo" && -x "$RUST_ROOT/bin/rustc" ]] || \
	    fatal "no cargo and rustc in $RUST_ROOT/bin"
	[[ -d "$RUST_ROOT/lib/rustlib/src/rust/library" ]] || \
	    fatal "the Rust toolchain in $RUST_ROOT lacks rust-src"

	[[ -n "$NATIVE_GCC_ROOT" ]] || NATIVE_GCC_ROOT=$(aarch64_native_gcc 10)
	[[ -n "$NATIVE_GCC_SHADOW_ROOT" ]] || \
	    NATIVE_GCC_SHADOW_ROOT=$(aarch64_native_gcc 14)
	[[ -x "$NATIVE_GCC_ROOT/bin/gcc" ]] || \
	    fatal "no native GCC 10 for the build tools"
	[[ -x "$NATIVE_GCC_SHADOW_ROOT/bin/gcc" ]] || \
	    fatal "no native GCC 14 for the build tools"

	for v in pkg python3 dmake gmake perl; do
		command -v $v >/dev/null || fatal "the build needs $v"
	done
}

#
# Settings appended to build.env for the Makefiles.
#
function aarch64_build_env
{
	cat <<EOF
NATIVE_CC=$NATIVE_GCC_ROOT/bin/gcc
AARCH64_CROSS=$AARCH64_CROSS
AARCH64_TRIPLE=$AARCH64_TRIPLE
AARCH64_SYSROOT=$AARCH64_SYSROOT
BRAICH_REPO=$BRAICH_REPO
RUST_ROOT=$RUST_ROOT
AARCH64_BHYVE_ROM=$AARCH64_BHYVE_ROM
PYTHON=python3
EOF
}

#
# The illumos nightly(1) environment for a cross build with "nightly -T
# aarch64".  nightly sets MACH to the target and sources this file more than
# once, so the target settings are guarded by MACH.
#
function aarch64_generate_env
{
	local nopts="-CiLmMNnt"
	local lprefix

	case $ILLUMOS_ENABLE_DEBUG in
	exclusive)
		nopts="${nopts}DF" ;;
	yes)
		nopts="${nopts}D" ;;
	no|"")
		;;
	*)
		fatal "unknown debug option $ILLUMOS_ENABLE_DEBUG" ;;
	esac

	lprefix=$(echo $conf_root | tr / _)

	cat > "projects/illumos/illumos.sh" <<EOF
NIGHTLY_OPTIONS="$nopts";			export NIGHTLY_OPTIONS
GATE="${RELEASE_VER}";				export GATE
CODEMGR_WS="$conf_root/projects/illumos";	export CODEMGR_WS
# NOTE: build_illumos modifies this initial constant
MAX_JOBS=128
DMAKE_MAX_JOBS=\$MAX_JOBS;			export DMAKE_MAX_JOBS

PARENT_WS="";					export PARENT_WS
CLONE_WS="http://hg.illumos.org/illumos-gate"	export CLONE_WS
STAFFER="nobody";				export STAFFER
BUILD_PROJECT="";				export BUILD_PROJECT
LOCKNAME="\`whoami\`_${lprefix}_nightly.lock";	export LOCKNAME
ATLOG="\$CODEMGR_WS/log";			export ATLOG
LOGFILE="\$ATLOG/nightly.log";			export LOGFILE
# There are no closed binaries for aarch64.
ON_CLOSED_BINS="";				export ON_CLOSED_BINS
REF_PROTO_LIST="\$PARENT_WS/usr/src/proto_list_\${MACH}";
						export REF_PROTO_LIST
ROOT="$conf_root/proto";			export ROOT
SRC="\$CODEMGR_WS/usr/src";			export SRC
VERSION="\$GATE";				export VERSION
PARENT_ROOT="$conf_root/proto";			export PARENT_ROOT
PARENT_TOOLS_ROOT="\$PARENT_WS/usr/src/tools/proto/root_\$NATIVE_MACH-nd"
						export PARENT_TOOLS_ROOT
PKGARCHIVE="\${CODEMGR_WS}/packages/\${MACH}/nightly";
						export PKGARCHIVE
MAKEFLAGS=ek;					export MAKEFLAGS
UT_NO_USAGE_TRACKING="1";			export UT_NO_USAGE_TRACKING
MULTI_PROTO="no";				export MULTI_PROTO
BUILD_TOOLS="\$SRC/tools/proto/root_\$NATIVE_MACH-nd/opt";
						export BUILD_TOOLS
SPRO_ROOT=/opt/SUNWspro;			export SPRO_ROOT
SPRO_VROOT=\$SPRO_ROOT;				export SPRO_VROOT
SUPPRESSPKGDEP=true;				export SUPPRESSPKGDEP

# The build tools run on the host and are built with its compilers.
i386_GNUC_ROOT="$NATIVE_GCC_ROOT";		export i386_GNUC_ROOT
i386_PRIMARY_CC="gcc10,$NATIVE_GCC_ROOT/bin/gcc,gnu";
						export i386_PRIMARY_CC
i386_PRIMARY_CCC="gcc10,$NATIVE_GCC_ROOT/bin/g++,gnu";
						export i386_PRIMARY_CCC
i386_SHADOW_CCS="gcc14,$NATIVE_GCC_SHADOW_ROOT/bin/gcc,gnu";
						export i386_SHADOW_CCS
i386_SHADOW_CCCS="gcc14,$NATIVE_GCC_SHADOW_ROOT/bin/g++,gnu";
						export i386_SHADOW_CCCS

aarch64_CROSS="$AARCH64_CROSS";			export aarch64_CROSS
aarch64_GNUC_ROOT="$AARCH64_CROSS";		export aarch64_GNUC_ROOT
aarch64_PRIMARY_CC="gcc14,$AARCH64_CROSS/bin/$AARCH64_TRIPLE-gcc,gnu";
						export aarch64_PRIMARY_CC
aarch64_PRIMARY_CCC="gcc14,$AARCH64_CROSS/bin/$AARCH64_TRIPLE-g++,gnu";
						export aarch64_PRIMARY_CCC
aarch64_SYSROOT="$AARCH64_SYSROOT";		export aarch64_SYSROOT

export PERL_VERSION=5.44
export PERL_PKGVERS=
export BUILDPERL32='#'

if [[ \${MACH} == "aarch64" ]]; then
	export ADJUNCT_PROTO="$AARCH64_SYSROOT"
	export GLD="$AARCH64_CROSS/bin/$AARCH64_TRIPLE-ld"
	export OBJCOPY="$AARCH64_CROSS/bin/$AARCH64_TRIPLE-objcopy"
	export OBJDUMP="$AARCH64_CROSS/bin/$AARCH64_TRIPLE-objdump"
	export ANSI_CPP="$AARCH64_CROSS/bin/$AARCH64_TRIPLE-cpp"
	export DTC="$AARCH64_CROSS/bin/dtc"
	export MKIMAGE="${AARCH64_MKIMAGE}"
	export PERL_MACH=aarch64
	export PERLDIR="$AARCH64_CROSS/usr/perl5/\${PERL_VERSION}"
fi

for v in {13..9}; do
	[[ -r "$AARCH64_SYSROOT/usr/include/python3.\$v/Python.h" ]] || continue
	PYTHON3_MINOR=\$v
	break
done
export PYTHON3_VERSION=3.\$PYTHON3_MINOR
export PYTHON3_PKGVERS=-3\$PYTHON3_MINOR

if [[ -d /usr/jdk/instances/openjdk11.0 ]]; then
	export JAVA_HOME=/usr/jdk/instances/openjdk11.0
	export JAVA_ROOT=/usr/jdk/instances/openjdk11.0
	export BLD_JAVA_11=
fi

ELFDUMP=/usr/bin/elfdump;			export ELFDUMP
LORDER=/usr/bin/lorder;				export LORDER
MCS=/usr/bin/mcs;				export MCS
NM=/usr/bin/nm;					export NM
STRIP=/usr/bin/strip;				export STRIP
TSORT=/usr/bin/tsort;				export TSORT
AR=/usr/bin/ar;					export AR
LD_TOXIC_PATH="\$ROOT/lib:\$ROOT/usr/lib";	export LD_TOXIC_PATH
BUILDVERSION_EXEC="${conf_root}/tools/build_etcrelease -g";
						export BUILDVERSION_EXEC
EOF
	[[ $? -eq 0 ]] || fatal "failed to write illumos nightly env file"
}
