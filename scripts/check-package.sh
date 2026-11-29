#!/bin/sh
# Copyright (C) 2026  Henrique Almeida <me@h3nc4.com>
# This file is part of XLibre Devuan, under the GNU General Public License version 3 or later.

# Fails when a package in the directory installs a path outside /opt/xlibre and /var/log/xlibre.
# Those two keep it installable beside Devuan's Xorg. A file anywhere else can conflict with Xorg's own.
set -eu

dir="${1:-dist}"
status=0
for deb in "${dir}"/*.deb; do
	[ -f "${deb}" ] || { echo "check-package.sh: no .deb in ${dir}" >&2; exit 1; }
	paths="$(dpkg-deb --contents "${deb}" | awk '{ print $6 }')"
	stray="$(printf '%s\n' "${paths}" |
		grep -vE '^\./$|^\./opt/$|^\./opt/xlibre(/|$)|^\./var/$|^\./var/log/$|^\./var/log/xlibre/$' || true)"
	if [ -n "${stray}" ]; then
		echo "${deb} ships paths outside /opt/xlibre:" >&2
		echo "${stray}" >&2
		status=1
	fi
	printf '%s\n' "${paths}" | grep -qx '\./opt/xlibre/libexec/Xorg\.wrap' || {
		echo "${deb} lacks the setuid wrapper" >&2
		status=1
	}
done
exit "${status}"
