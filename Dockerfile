# Copyright (C) 2026  Henrique Almeida
# This file is part of XLibre Devuan.
#
# XLibre Devuan is free software: you can redistribute it and/or modify
# it under the terms of the GNU General Public License as published by
# the Free Software Foundation, either version 3 of the License, or
# (at your option) any later version.
#
# XLibre Devuan is distributed in the hope that it will be useful,
# but WITHOUT ANY WARRANTY; without even the implied warranty of
# MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
# GNU General Public License for more details.
#
# You should have received a copy of the GNU General Public License
# along with XLibre Devuan.  If not, see <https://www.gnu.org/licenses/>.

########################################
# Versions
ARG XLIBRE_VERSION="25.2.3"
ARG LIBINPUT_VERSION="25.0.1"
ARG AMDGPU_VERSION="25.1.2"
ARG REVISION="2"

########################################
# Build stage
FROM docker.io/devuan/devuan:ceres@sha256:3d5540bcbefb828c19ddf0f8ec885654b8561e9dc0186e667803ebc2371274c4 AS build
ARG XLIBRE_VERSION
ARG LIBINPUT_VERSION
ARG AMDGPU_VERSION
ARG REVISION
ARG BUILD_STAMP=""

RUN sed -n 's/^deb /deb-src /p' /etc/apt/sources.list >> /etc/apt/sources.list \
 && apt-get update \
 && apt-get build-dep -y --no-install-recommends xorg-server xserver-xorg-input-libinput xserver-xorg-video-amdgpu \
 && apt-get install -y --no-install-recommends ca-certificates git meson ninja-build libxcvt-dev dpkg-dev

RUN git clone --depth 1 --branch "xlibre-xserver-${XLIBRE_VERSION}" https://github.com/X11Libre/xserver.git /src/xserver \
 && git clone --depth 1 --branch "xlibre-xf86-input-libinput-${LIBINPUT_VERSION}" https://github.com/X11Libre/xf86-input-libinput.git /src/libinput \
 && git clone --depth 1 --branch "xlibre-xf86-video-amdgpu-${AMDGPU_VERSION}" https://github.com/X11Libre/xf86-video-amdgpu.git /src/amdgpu

# Everything lands under /opt/xlibre and replaces no file of Devuan's Xorg. Logs, xkb and the Xwrapper.config policy stay on the system paths.
# The second install, without DESTDIR, gives the driver builds below the xorg-server.pc they compile against.
WORKDIR /src/xserver
RUN meson setup build --prefix=/opt/xlibre --sysconfdir=/etc --localstatedir=/var \
    -Dxorg=true -Dxvfb=false -Dxnest=false -Dxephyr=false -Dglamor=true -Dudev=true \
    -Dsystemd_logind=false -Dsuid_wrapper=true -Ddocs=false -Ddevel-docs=false \
    -Dlog_dir=/var/log/xlibre -Dxkb_dir=/usr/share/X11/xkb -Dxkb_output_dir=/var/lib/xkb -Dxkb_bin_dir=/usr/bin \
    -Ddefault_font_path=/usr/share/fonts/X11/misc,/usr/share/fonts/X11/100dpi/:unscaled,/usr/share/fonts/X11/75dpi/:unscaled,/usr/share/fonts/X11/Type1,built-ins \
 && ninja -C build \
 && DESTDIR=/pkg ninja -C build install \
 && ninja -C build install

WORKDIR /src/libinput
RUN PKG_CONFIG_PATH=/opt/xlibre/lib/x86_64-linux-gnu/pkgconfig meson setup build --prefix=/opt/xlibre \
 && ninja -C build \
 && DESTDIR=/pkg ninja -C build install

# The driver's own moduledir default misses the server's versioned xlibre-25 directory, so it takes the server's from pkg-config.
WORKDIR /src/amdgpu
RUN export PKG_CONFIG_PATH=/opt/xlibre/lib/x86_64-linux-gnu/pkgconfig \
 && meson setup build --prefix=/opt/xlibre -Dmoduledir="$(pkg-config --variable=moduledir xorg-server)" \
 && ninja -C build \
 && DESTDIR=/pkg ninja -C build install

# XLibre's own NVIDIA OutputClass looks in this directory, and the driver itself comes from Devuan's nvidia packages.
# Symlinks keep the two in step across a driver upgrade with no rebuild here. The .debian samples under /etc belong to Xorg's packaging.
RUN rm -rf /pkg/etc \
 && nv=/pkg/opt/xlibre/lib/x86_64-linux-gnu/nvidia/xorg \
 && mkdir -p "${nv}" /pkg/var/log/xlibre \
 && ln -s /usr/lib/xorg/modules/drivers/nvidia_drv.so "${nv}/nvidia_drv.so" \
 && ln -s /usr/lib/xorg/modules/extensions/libglxserver_nvidia.so "${nv}/libglxserver_nvidia.so"

# CI passes the commit time as BUILD_STAMP, so a rebuild of the same versions never reuses a published file name.
WORKDIR /src/deb
RUN version="${XLIBRE_VERSION}-${REVISION}${BUILD_STAMP:++${BUILD_STAMP}}" \
 && mkdir -p debian /pkg/DEBIAN /out \
 && printf 'Source: xlibre-opt\n\nPackage: xlibre-opt\nArchitecture: amd64\n' > debian/control \
 && find /pkg -type f -exec sh -c 'head -c 4 "$1" | grep -q ELF' _ {} \; -print > elf.txt \
 && dpkg-shlibdeps -O --ignore-missing-info -l/pkg/opt/xlibre/lib/x86_64-linux-gnu $(cat elf.txt) > shlibs.txt \
 && deps="$(sed -n 's/^shlibs:Depends=//p' shlibs.txt)" \
 && printf '%s\n' \
    "Package: xlibre-opt" \
    "Version: ${version}" \
    "Architecture: amd64" \
    "Maintainer: h3nc4 <me@h3nc4.com>" \
    "Section: x11" \
    "Priority: optional" \
    "Depends: ${deps}, x11-xkb-utils, xkb-data" \
    "Description: XLibre X server ${XLIBRE_VERSION} under /opt/xlibre" \
    " XLibre ${XLIBRE_VERSION} with xf86-input-libinput ${LIBINPUT_VERSION} and xf86-video-amdgpu ${AMDGPU_VERSION}, installed beside the" \
    " distribution's Xorg. Start it with startx -- /opt/xlibre/bin/X." \
    > /pkg/DEBIAN/control \
 && dpkg-deb --root-owner-group --build /pkg "/out/xlibre-opt_${version}_amd64.deb" \
 && dpkg-deb --info "/out/xlibre-opt_${version}_amd64.deb"

########################################
# Output stage, holding the package alone so a local build output exports just the .deb
FROM scratch
COPY --from=build /out/ /
