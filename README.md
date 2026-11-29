# XLibre Devuan

A Devuan ceres package of the [XLibre](https://github.com/X11Libre/xserver) X server with its libinput and amdgpu drivers, installed under `/opt/xlibre` beside the distribution's Xorg.

**Why use this?** Devuan doesn't package XLibre, and the upstream Debian packages replace `xserver-xorg-core`, while this one leaves every file of Xorg alone. Xorg remains installed next to it, and either server can start a session. Removing the package leaves Xorg exactly as it was.

## Installing

The package is published as an apt repository at `apt.h3nc4.com` for Devuan ceres on amd64. Its signing key has the fingerprint `13F99F470D1DED8047781E11FE06EC689335F63E`:

```sh
curl -fsSL https://apt.h3nc4.com/h3nc4-apt.asc | sudo tee /usr/share/keyrings/h3nc4-apt.asc >/dev/null
gpg --show-keys /usr/share/keyrings/h3nc4-apt.asc

cat <<EOF | sudo tee /etc/apt/sources.list.d/h3nc4-apt.sources
Types: deb
URIs: https://apt.h3nc4.com
Suites: ceres
Components: main
Signed-By: /usr/share/keyrings/h3nc4-apt.asc
EOF

sudo apt update
sudo apt install xlibre-opt
```

The server is `/opt/xlibre/bin/X`. It reads the same `/etc/X11/Xwrapper.config` and `/etc/X11/xorg.conf.d` as Xorg, and logs to `/var/log/xlibre/`.

## Starting a session

`startx` takes a server path as the first argument after `--`:

```sh
startx ~/.config/X11/xinitrc -- /opt/xlibre/bin/X vt7
```

Leaving the path out, or naming `/usr/bin/X`, starts Xorg again with the same xinitrc and configuration.

## Drivers

The package builds the drivers its hosts use from X11Libre's own sources: libinput for input, and amdgpu for AMD graphics. Other GPUs fall back to the modesetting driver inside the server. A new driver is one more clone and meson build in the Dockerfile, with its version as an `ARG` that Renovate tracks.

## NVIDIA

XLibre loads the proprietary NVIDIA driver without `IgnoreABI`. The package links its NVIDIA module directory to the driver files that Devuan's nvidia packages install. A driver upgrade doesn't need a rebuild here. The NVIDIA driver needs real root rights. `needs_root_rights=yes` in `Xwrapper.config` grants them through the setuid wrapper in the package.

## Building

The build runs in a pinned Devuan ceres image. The package then links against the same libraries the host has. Its only output is the `.deb`:

```sh
docker build --output type=local,dest=dist .
```

That writes `dist/xlibre-opt_<version>_amd64.deb`, which `apt install ./dist/xlibre-opt_*_amd64.deb` installs without the repository.

## Publishing

`.github/workflows/ci.yaml` builds the package on every push and pull request, and checks that nothing in it lies outside `/opt/xlibre`. A push to `main` then attaches the `.deb` to a GitHub Release and sends a `repository_dispatch` to [h3nc4/apt](https://github.com/h3nc4/apt). That repository collects the releases of every h3nc4 package into one signed index on `apt.h3nc4.com`.

CI passes the commit time as `BUILD_STAMP`. The version becomes `25.2.3-2+20261119193000` or similar, and the release is tagged with it. A rebuild of the same sources then gets a newer version, and apt upgrades to it. Old releases stay downloadable.

The dispatch uses the h3nc4 automerge app's token, from the `AUTOMERGE_APP_PRIVATE_KEY` secret.

## Updating

Renovate bumps `XLIBRE_VERSION`, the driver versions and the base image digest in the Dockerfile. Ceres moves fast, and an upgrade that changes a library the server links against, such as Mesa, libdrm or libinput, needs a rebuild.
