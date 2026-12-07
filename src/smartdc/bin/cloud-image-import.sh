#!/bin/bash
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
# Import a distribution's raw cloud disk image as a bhyve image: check it
# against the distribution's checksum file (and that file's signature when
# one is given), write it to a zvol, and install the zvol with imgadm.
#

set -o errexit -o pipefail
export PATH=/usr/bin:/usr/sbin:/sbin
umask 077

CACERT=/usr/share/ca-certificates/cacert.pem
POOL=zones
MAXBYTES=$((64 * 1024 * 1024 * 1024))

usage()
{
	cat >&2 <<USAGE
Usage: cloud-image-import -s SUMS [-g SIG -k KEY] [-n NAME] [-v VERSION]
                          [-o OS] [-d DESCRIPTION] IMAGE

IMAGE, SUMS and SIG are local files or https URLs.  IMAGE is a raw disk
image, optionally compressed (.xz, .gz) or in a tar archive (.tar, .tar.xz,
.tar.gz, .tgz) that holds one file.  SUMS is the distribution's SHA256SUMS or
SHA512SUMS file, which must list IMAGE by name; "-s none" skips the check.
SIG is a detached OpenPGP signature of SUMS, checked with the public key(s)
in the local file KEY.  OS is linux (default), bsd, illumos, windows or
other.  Images larger than 64 GiB are refused.
USAGE
	exit 2
}

fatal()
{
	echo "cloud-image-import: $*" >&2
	exit 1
}

work=
zvol=
cleanup()
{
	set +o errexit
	[[ -n $zvol ]] && zfs destroy -r "$zvol" >/dev/null 2>&1
	[[ -n $work ]] && rm -rf "$work"
	return 0
}
trap cleanup EXIT

# fetch SOURCE DEST: download an https URL, or copy a local file.
fetch()
{
	case $1 in
	https://*)
		curl -fsSL --proto =https --proto-redir =https --tlsv1.2 \
		    --max-filesize "$MAXBYTES" --cacert "$CACERT" \
		    -o "$2" -- "$1" ||
		    fatal "cannot download $1"
		;;
	*://*)
		fatal "only https URLs are supported: $1"
		;;
	*)
		[[ -f $1 ]] || fatal "no such file: $1"
		(( $(stat -L -c %s -- "$1") <= MAXBYTES )) ||
		    fatal "$1 is larger than 64 GiB"
		cp -- "$1" "$2"
		;;
	esac
}

sums='' sig='' key='' name='' version='' os=linux desc=''
while getopts "s:g:k:n:v:o:d:" opt; do
	case $opt in
	s) sums=$OPTARG ;;
	g) sig=$OPTARG ;;
	k) key=$OPTARG ;;
	n) name=$OPTARG ;;
	v) version=$OPTARG ;;
	o) os=$OPTARG ;;
	d) desc=$OPTARG ;;
	*) usage ;;
	esac
done
shift $((OPTIND - 1))
(( $# == 1 )) && [[ -n $sums ]] || usage
image=$1
[[ -n $sig && -z $key || -z $sig && -n $key ]] && usage
[[ -n $sig && $sums == none ]] && usage
[[ -z $key || ( $key != *://* && -f $key ) ]] ||
    fatal "KEY must be a local file"

[[ $(zonename) == global && $(id -u) == 0 ]] ||
    fatal "must be run as root in the global zone"

file=${image##*/}
file=${file%%\?*}
[[ $file =~ ^[A-Za-z0-9][A-Za-z0-9._+-]*$ ]] ||
    fatal "cannot use image file name \"$file\""

base=$file
for ext in .tar.xz .tar.gz .tgz .tar .xz .gz .raw .img; do
	base=${base%"$ext"}
done
[[ -n $name ]] || name=$base
[[ -n $version ]] || version=$(date -u +%Y%m%d)
[[ -n $desc ]] || desc="$name $version, imported from $file"
[[ $name =~ ^[A-Za-z0-9][A-Za-z0-9._-]{0,127}$ ]] || fatal "bad name: $name"
[[ $version =~ ^[A-Za-z0-9][A-Za-z0-9._-]{0,127}$ ]] ||
    fatal "bad version: $version"
[[ $os =~ ^(linux|bsd|illumos|windows|other)$ ]] || fatal "bad os: $os"
[[ ${#desc} -le 512 && $desc =~ ^[\ -~]*$ && $desc != *[\"\\]* ]] ||
    fatal "bad description (printable ASCII without quotes or backslashes)"

work=$(mktemp -d /var/tmp/cloud-image-import.XXXXXX)

# Local images are copied too, so that the bytes checked are the ones used.
[[ $image == https://* ]] && echo "Downloading $image"
fetch "$image" "$work/$file"
src=$work/$file

if [[ $sums == none ]]; then
	echo "WARNING: not checking $file against a checksum" >&2
else
	fetch "$sums" "$work/sums"
	if [[ -n $sig ]]; then
		fetch "$sig" "$work/sums.sig"
		fetch "$key" "$work/key"
		mkdir -m 700 "$work/gnupg"
		gpg --batch --quiet --homedir "$work/gnupg" --import \
		    "$work/key" 2>/dev/null || fatal "cannot read key $key"
		status=$(gpg --batch --homedir "$work/gnupg" --status-fd 1 \
		    --verify "$work/sums.sig" "$work/sums" 2>/dev/null) ||
		    fatal "bad signature on $sums"
		fpr=$(awk '$2 == "VALIDSIG" { print $3; exit }' <<< "$status")
		[[ -n $fpr ]] || fatal "bad signature on $sums"
		echo "Good signature on $sums from key $fpr"
	fi
	# GNU style: "<hex>  <name>" or "<hex> *<name>".
	want=$(awk -v f="$file" '
	    { n = $2; sub(/^\*/, "", n); sub(/^\.\//, "", n) }
	    NF == 2 && n == f { print $1; exit }' "$work/sums")
	case ${#want} in
	64) alg=sha256 ;;
	128) alg=sha512 ;;
	*) fatal "$file is not listed in $sums with a SHA-256 or SHA-512" ;;
	esac
	echo "Checking the $alg checksum of $file"
	have=$(digest -a "$alg" "$src")
	[[ ${have,,} == "${want,,}" ]] || fatal "checksum mismatch for $file"
fi

# Decompress with a size limit; an archive must hold one regular file.
case $file in
*.tar.xz | *.tar.gz | *.tgz | *.tar)
	list=$(gtar -tvf "$src") || fatal "cannot read $file"
	[[ $(wc -l <<< "$list") -eq 1 && $list == -* ]] ||
	    fatal "$file must hold exactly one regular file"
	member=$(gtar -tf "$src")
	[[ $member =~ ^[A-Za-z0-9][A-Za-z0-9._-]*$ ]] ||
	    fatal "$file holds a file with an unusable name"
	gtar -xOf "$src" -- "$member" | head -c $((MAXBYTES + 1)) \
	    > "$work/disk.raw" || fatal "cannot unpack $file"
	raw=$work/disk.raw
	;;
*.xz)
	xz -dc "$src" | head -c $((MAXBYTES + 1)) > "$work/disk.raw" ||
	    fatal "cannot unpack $file"
	raw=$work/disk.raw
	;;
*.gz)
	gzip -dc "$src" | head -c $((MAXBYTES + 1)) > "$work/disk.raw" ||
	    fatal "cannot unpack $file"
	raw=$work/disk.raw
	;;
*)
	raw=$src
	;;
esac
[[ $raw != "$src" ]] && rm -f "$src"

magic=$(od -An -tx1 -N4 "$raw" | tr -d ' \n')
[[ $magic != 514649fb ]] ||
    fatal "$file is a qcow2 image; use the distribution's raw image"

bytes=$(stat -c %s "$raw")
(( bytes > 0 )) || fatal "$file is empty"
(( bytes <= MAXBYTES )) || fatal "$file is larger than 64 GiB"
mib=$(( (bytes + 1048575) / 1048576 ))
uuid=$(uuid -v4)

echo "Writing $mib MiB to a zvol"
zfs create -o compression=lz4 -V "${mib}m" "$POOL/cloud-image-import-$uuid"
zvol=$POOL/cloud-image-import-$uuid
dd if="$raw" of="/dev/zvol/dsk/$zvol" bs=1024k 2>/dev/null
sync
rm -f "$raw"
zfs snapshot "$zvol@final"
zfs send "$zvol@final" > "$work/image.zfs"
zfs destroy -r "$zvol"
zvol=

sha1=$(digest -a sha1 "$work/image.zfs")
size=$(stat -c %s "$work/image.zfs")
cat > "$work/manifest.json" <<MANIFEST
{
  "v": 2,
  "uuid": "$uuid",
  "owner": "00000000-0000-0000-0000-000000000000",
  "name": "$name",
  "version": "$version",
  "state": "active",
  "disabled": false,
  "public": false,
  "published_at": "$(date -u +%Y-%m-%dT%H:%M:%SZ)",
  "type": "zvol",
  "os": "$os",
  "image_size": $mib,
  "files": [ { "sha1": "$sha1", "size": $size, "compression": "none" } ],
  "description": "$desc",
  "requirements": { "brand": "bhyve", "bootrom": "uefi" }
}
MANIFEST

imgadm install -m "$work/manifest.json" -f "$work/image.zfs"
echo "Imported $name $version as image $uuid"
