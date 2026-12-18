# Running the virtual RG34XX-SP on your own computer

The virtual handheld is QEMU with our `rg34xxsp` machine added. QEMU from a package manager or from qemu.org does
**not** have that machine, so you build it from this repository: `build-qemu.sh` clones QEMU at the pinned release
(v11.1.4, the newest stable release on qemu.org as of 2026-12-18), adds the files under `qemu/`, and builds only the
64-bit Arm system emulator. Then `h700-test.sh` boots a ReduxOS device image on it and checks it.

## What is tested where

| Host | Build (`build-qemu.sh`) | Test (`h700-test.sh`) | Status |
|---|---|---|---|
| Linux, Ubuntu 24.04 (x86-64) | yes | yes | **Tested**: CI (GitHub `ubuntu-24.04` runners) and the project's cloud machines run exactly this |
| Windows 10/11 through WSL2 with Ubuntu 24.04 | yes | yes | Not tested yet. Inside WSL2 it is the same Ubuntu, so the Linux steps apply unchanged |
| Windows, native (MSYS2) | possible in principle | no | Not tested. QEMU itself builds on MSYS2, but our scripts are bash with GNU and Linux tools (`debugfs`, `sfdisk`, `stat -c`, `cp --sparse`), so use WSL2 |
| macOS (Homebrew) | possible in principle | no | Not tested. QEMU builds with Homebrew, but our scripts use GNU tools that macOS lacks (`sha256sum`, `stat -c`, `cp --sparse`, `debugfs`, `sfdisk`). Use a Linux VM (UTM, Lima, OrbStack, Docker) with Ubuntu 24.04 and follow the Linux steps |

So the supported way on every computer is **Ubuntu 24.04**: directly, in WSL2 on Windows, or in a VM on a Mac.
Nothing here needs root except installing packages, and nothing is written to a card or to the image you test
(the test works on a copy).

## What the computer needs

- **CPU:** any 64-bit x86 or Arm CPU. The guest is emulated in software (TCG), so no virtualization extension
  and no special GPU are needed; the Mali GPU is a software model.
- **Memory:** 4 GB or more free. The guest gets 2 GB (`-m 2G`); the parallel build needs a few GB more on many cores (`JOBS=2 ./build-qemu.sh` uses less).
- **Disk:** about 1 GB for the build (665 MB for QEMU's source and build tree, 118 MB for the finished
  `qemu-system-aarch64`), plus about 5 GB per test run: the image is unpacked to a temporary copy grown to 4 GB
  (sparse, so less is really written). Put the image somewhere with room; reports land next to it.
- **Time:** the build takes about 4 minutes on 4 cores (about 8 CPU-minutes). A normal test run takes 7 to 10
  minutes, the card-boot run about 2, the GPU run about 5 plus about 8 for the shader presets.
- **Network:** only for the first build (QEMU's source from gitlab.com and the subprojects its build pins).

## Linux (Ubuntu 24.04), and Windows through WSL2

On Windows, first install WSL2 with Ubuntu 24.04 (PowerShell as administrator: `wsl --install -d Ubuntu-24.04`),
open the Ubuntu shell and do the rest there. Keep the files inside the Linux file system (`~/...`), not under
`/mnt/c`, which is much slower.

```sh
# build tools (QEMU's own list for Debian/Ubuntu is "apt build-dep qemu"; this is the subset our build uses)
sudo apt update
sudo apt install -y git build-essential ninja-build python3-venv pkg-config \
    libglib2.0-dev libpixman-1-dev libslirp-dev flex bison
# test tools (ffmpeg is optional: it makes the video engine's test streams; without it those rows are "info")
sudo apt install -y mtools e2fsprogs fdisk zstd python3 ffmpeg

git clone https://github.com/wilcox101-maker/ReduxOS-vHardware-Testing-Environment-.git vhw
cd vhw
./build-qemu.sh                                  # -> out/qemu-system-aarch64 and out/BUILD-INFO.txt
python3 h700ctl.py selftest out/qemu-system-aarch64   # quick check, no image needed
```

`meson` comes from QEMU's own source tree (it creates a Python venv, hence `python3-venv`); you do not install it.

## The image to test

Use a ReduxOS **device** image (`reduxos-rg34xxsp-...-deb-lpddr4.img.zst`), not the CI-profile image: the device
image has the H700 kernel and device tree the machine is built for. Get one by building ReduxOS (its
`docs/build.md`) or from the `reduxos-device-lpddr4-<run>` artifact of ReduxOS's `device-image.yml` on GitHub
Actions (kept 14 days). Pass the `.img.zst` or an unpacked `.img`; you do not need to resize it, the test does that
on its copy (QEMU's SD card model only takes power-of-two sizes, so the copy is grown to 4 GB or the next power of two).

```sh
./h700-test.sh ~/images/reduxos-rg34xxsp-...-deb-lpddr4.img.zst              # normal run
./h700-test.sh --card-boot ~/images/reduxos-rg34xxsp-...-deb-lpddr4.img.zst  # through its own SPL, TF-A, u-boot
./h700-test.sh --gpu ~/images/reduxos-rg34xxsp-...-deb-lpddr4.img.zst        # with the Mali-G31 model on
```

Each run writes `<image>.h700.txt` (the report: one PASS/FAIL/info row per check), `.log` (the console), `.host.txt`
and `.screen-*.png` (panel pictures) next to the image. `H700_SHADERS=<file>` picks the shader presets the GPU run
draws (one per line); `QEMU=<path>` picks another build. The README lists every option.

## Watching or driving it by hand

The machine has no window of its own. Start it as in the README's "By hand" section with `-vnc 127.0.0.1:0` and
open any VNC viewer at `127.0.0.1:5900` to see the 720x480 panel; the controls are keyboard keys (README, controls
table), and `h700ctl.py` presses them or takes screenshots over QMP. In WSL2, a Windows VNC viewer reaches
`localhost:5900` directly.

## macOS and native Windows, if you want to try

These are not supported by our scripts today; this is what QEMU's own documentation says for building QEMU itself
(qemu.org/docs/master/devel/build-environment.html), for anyone who wants to port the scripts:

- **macOS:** `brew install $(brew deps --include-build qemu)`, plus `brew install libslirp`. Our scripts would also
  need GNU coreutils (`brew install coreutils`), `e2fsprogs` and `mtools`, and changes where they call Linux-only
  tools.
- **Windows (MSYS2):** install MSYS2, open the MINGW64 shell (UCRT64 also works; CLANGARM64 on Arm Windows), and
  install QEMU's package list from that page with `pacman -S`, plus `${MINGW_PACKAGE_PREFIX}-libslirp`. The test
  script would not run there.

Desk only: whatever the host, a pass on the virtual handheld is not a bench pass on the real RG34XX-SP.
