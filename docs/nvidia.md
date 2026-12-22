# NVIDIA image

`ghcr.io/huntedraven7/keel-nvidia` is Keel with the NVIDIA open kernel modules, the userspace
driver and the NVIDIA Container Toolkit (CDI). It is a separate image because the modules must be
built for the exact kernel ([ADR 0003](adr/0003-nvidia-is-a-separate-image.md), issue #7). It is built
from the same BuildStream project as `ghcr.io/huntedraven7/keel`, as `oci/keel-nvidia.bst`, and stacks
on the base image work (#3, PR #27).

Status: assembled and linted without a GPU; never booted on hardware. See "What was and was not validated".

## Supported hardware

- GPUs with the open kernel modules: **Turing and newer**. GeForce GTX 16xx and RTX 20/30/40/50,
  Quadro RTX, T4, A-, L-, H- and B-series data center GPUs.
- **Not supported:** Pascal, Maxwell, Kepler and Volta (V100). NVIDIA's open modules do not support
  them and Keel ships no closed-source module. Use the plain `keel` image; the GPU then runs on nouveau.
- **x86_64 only.** Dakota's driver element downloads only the x86_64 installer, so `oci/keel-nvidia.bst`
  refuses to build for aarch64.
- Headless use is the target: CUDA, NVML (`nvidia-smi`), NVENC/NVDEC, and containers. The image also
  holds the OpenGL, Vulkan and EGL libraries that come with the driver, so graphics containers work.
  It ships no display server.

## How the image is built

`oci/keel-nvidia.bst` does not copy the definition of `oci/keel.bst`. It reuses `oci/keel-base.bst`
(the same root file system) and appends **one overlay layer**, `nvidia/overlay.bst`, in place of the
boot layer that `oci/keel.bst` appends. Dakota builds its own boot layer the same way.

```
oci/keel-base.bst                  root file system of the plain image, with the keel-nvidia identity
  + nvidia/overlay.bst             one top layer:
      dakota.bst:oci/layers/boot.bst   kernel, initramfs (the plain image's boot layer)
      nvidia/signed-modules.bst        nvidia, nvidia-modeset, nvidia-drm, nvidia-uvm, nvidia-peermem
      depmod over kernel and NVIDIA modules, and a rebuilt /etc/ld.so.cache
      nvidia/stack.bst
        drivers-userspace.bst          libraries, nvidia-smi, nvidia-persistenced, GSP firmware
        container-toolkit.bst          nvidia-ctk, nvidia-cdi-hook, nvidia-cdi-refresh units
        config.bst                     kargs, modprobe, units (files/nvidia/config)
        mok-cert.bst                   the signing certificate for `mokutil --import`
```

### Identity: `image_variant`

The image says `keel-nvidia` where the plain image says `keel`, and it changes nothing else. The project option
`image_variant` (`project.conf`, values `keel` and `keel-nvidia`, default `keel`) selects it. The elements that
generate the files read it, so no overlay replaces `os-release` (Dakota's `finalize-overlay` rejects that):

| Where | Plain image | NVIDIA image |
| --- | --- | --- |
| `IMAGE_ID`, `IMAGE_NAME` in `/usr/lib/os-release` | `keel` | `keel-nvidia` |
| `IMAGE_REF` | `...ghcr.io/huntedraven7/keel` | `...ghcr.io/huntedraven7/keel-nvidia` |
| `PRETTY_NAME` | `Keel` | `Keel (keel-nvidia)` |
| `image-name`, `image-ref` in `image-info.json` | `keel`, `...keel` | `keel-nvidia`, `...keel-nvidia` |
| OCI `title`, `description`, `ref.name` | `Keel`, `...keel:latest` | `Keel (keel-nvidia)`, `...keel-nvidia:latest` |
| `ID` | `keel` | **`keel`** |
| `SYSEXT_LEVEL` | `26.08` | **`26.08`** |

`ID` and `SYSEXT_LEVEL` (`sysext-level` in `include/keel.yml`) are the same on purpose: a sysext built for
`ID=keel` merges on both images. `bootc upgrade` follows the registry reference the machine was installed from,
not `os-release`.

Build the NVIDIA image with `--option image_variant keel-nvidia`. `just build-nvidia` and `just export-nvidia`
do that, and they keep any `BST_FLAGS` you set. `oci/keel-nvidia.bst` fails at build time without the option.
The option changes the cache key of `keel/os-release.bst` and of every element that stages it, so the two images
share Dakota's elements and the packages but build their own stacks and `oci/keel-base.bst`. The plain image's
`os-release` and `image-info.json` are byte-identical to those before the option existed.
`just export` copies the title and description labels of the BuildStream image into the `Containerfile`
(`IMAGE_TITLE`, `IMAGE_DESCRIPTION`), so the squashed image keeps them.

`keel/extra.bst` stays empty. It feeds every image, so putting NVIDIA there would put the driver in
the plain image. A later variant uses the same pattern: reuse `oci/keel-base.bst`, add one overlay
element and one ownership element. Do not copy `oci/keel-base.bst`.

The driver, the toolkit and the kernel modules are Dakota's own elements (`dakota.bst:bluefin-nvidia/*`),
which Dakota's CI builds and caches. At the current pin 519 of the 553 elements in the graph are
downloaded and nothing NVIDIA compiles in Keel's CI. Their runtime dependencies are not copied: the
overlay layer holds only NVIDIA files (each is a `filter` element, see `elements/nvidia/`).

### Same kernel, by construction

The modules come from `bluefin-nvidia/nvidia-drivers.bst`, which builds against Dakota's
`core/linux-fdsdk.bst`. The boot layer comes from `oci/layers/boot-stack.bst`, which uses the same
element (checked with `bst show`: one cache key for both, `2415315f` at the current pin). The kernel
is 7.3.10 at this pin. `nvidia/overlay.bst` also fails if `/usr/lib/modules` holds more than one kernel
version, if no NVIDIA module is present, or if `modules.dep` does not list `nvidia.ko` (upstream's
`nvidia-cdi-refresh.service` skips itself in that case).

### What the overlay changes in the base

Only `/etc/ld.so.cache`. `files/nvidia/overlay/overlay_prefixes.py` fails the build if the overlay
replaces any other file of the base, and passes the allowed paths to Dakota's `finalize-overlay`.

### Parts of Dakota's driver element that Keel drops

`/usr/lib/i386-linux-gnu` (600 MB of 32-bit libraries), the Wine DLLs for DLSS, and `nvidia-settings`.
The userspace is about 1.1 GB unpacked after that, plus 99 MB of GSP firmware.

## Driver version policy

Keel does not pick a driver version. It uses the one in Dakota's `bluefin-nvidia/nvidia-drivers.bst` at
the pinned commit: **620.85.02**, from
`https://download.nvidia.com/XFree86/Linux-x86_64/620.85.02/NVIDIA-Linux-x86_64-620.85.02.run`,
sha256 `7e4d8a1e690ca3d4b9bd5650d19450b864ef970eb4d0a8b3a74dfcb84395e534`. That is the value of
NVIDIA's `latest.txt` on 2026-12-22, and the checksum was recomputed from the downloaded file.
Reasons to follow Dakota: its CI builds and caches the driver and the modules against the same kernel,
and Dakota's `scripts/update_sources.py` already tracks point releases of that driver branch.
Moving the driver by itself would need a Keel-owned driver element, which means compiling the modules
in Keel's CI. Do that only if Dakota's branch stops fitting.

Toolkit: NVIDIA Container Toolkit v1.20.3, from the same Dakota pin.

## Updating

`bootc upgrade` (or `ujust update`) then a reboot. The image carries the driver, the modules and the
kernel together, so there is no module rebuild on the host and no mismatch after an update. A new
driver version arrives with a Dakota pin bump (`just update-dakota`, see
[base-image.md](base-image.md)). Check these after every bump, because Keel repeats part of them:

| Dakota file (at the new pin) | Keel copy |
| --- | --- |
| `elements/bluefin-nvidia/nvidia-drivers.bst` | `elements/nvidia/drivers-userspace.bst` (split domains, paths pruned in `overlay.bst`) |
| `elements/bluefin-nvidia/nvidia-container-toolkit.bst` | `elements/nvidia/container-toolkit.bst` |
| `elements/bluefin-nvidia/nvidia-signed-modules.bst` | `elements/nvidia/signed-modules.bst`, `files/nvidia/signing/sign-modules.sh` |
| `elements/bluefin-nvidia/nvidia-kargs.bst`, `nvidia-modprobe-config.bst`, `nvidia-device-nodes.bst` | `files/nvidia/config/` |
| `elements/oci/layers/bluefin-nvidia-boot.bst`, `include/boot-layer.yml` | `elements/nvidia/overlay.bst` (kernel and depmod checks) |
| `elements/oci/bluefin-nvidia.bst` | `elements/oci/keel-nvidia.bst` |

## Configuration the image ships

| What | Where |
| --- | --- |
| Kernel arguments `rd.driver.blacklist=nouveau modprobe.blacklist=nouveau nvidia-drm.modeset=1 nvidia-drm.fbdev=1` | `/usr/lib/bootc/kargs.d/10-nvidia.toml` (bootc applies it on install, switch and upgrade) |
| nouveau blacklist, `nvidia-drm` options | `/usr/lib/modprobe.d/blacklist-nouveau.conf`, `nvidia.conf` |
| Load `nvidia`, `nvidia-modeset`, `nvidia-drm`, `nvidia-uvm` at boot | `/usr/lib/modules-load.d/nvidia.conf` |
| `/dev/nvidia*` nodes at boot | `keel-nvidia-device-nodes.service` |
| Persistence daemon (user `nvidia-persistenced`) | `nvidia-persistenced.service`, `/usr/lib/sysusers.d/nvidia-persistenced.conf` |
| CDI specification at boot and after driver changes | `nvidia-cdi-refresh.path` and `.service` (NVIDIA's units) plus `nvidia-cdi-refresh.service.d/10-keel.conf` (ordering after the device nodes) |
| GSP firmware | `/usr/lib/firmware/nvidia/620.85.02/` |
| Signing certificate | `/usr/share/keel/secure-boot/keel-nvidia-signing.der` |

All units are enabled in the image with `multi-user.target.wants` symlinks, plus a preset
(`80-keel-nvidia.preset`). A preset alone would apply on first boot only, and a system that upgrades
into this image would not get the units. On a machine without an NVIDIA GPU the module load fails once
and each unit skips itself through `ConditionPathExists`.

Suspend and hibernate are masked in Keel (#8), so the image sets none of the video memory
preservation options that Dakota sets for desktops. Dakota's `nvidia-suspend.service` and friends are in
the image and never run.

## Containers: Podman and Docker with CDI

`nvidia-cdi-refresh.service` runs `nvidia-ctk cdi generate` at boot, after the modules are loaded and the
device nodes exist, and writes `/var/run/cdi/nvidia.yaml`. `nvidia-cdi-refresh.path` runs it again when
`nvidia-ctk` or the modules' `modules.dep` change. The specification lives in `/var/run`, so it is
regenerated on every boot. Keel ships no `nvidia-container-runtime` and no `libnvidia-container`.

```sh
nvidia-ctk cdi list                       # nvidia.com/gpu=0, nvidia.com/gpu=all, ...
podman run --rm --device nvidia.com/gpu=all ubuntu nvidia-smi -L
docker run --rm --device nvidia.com/gpu=all ubuntu nvidia-smi -L
```

Keel has no SELinux policy, so Podman needs no `--security-opt=label=disable`. Add it if you run an
SELinux policy of your own.

**Docker.** Docker Engine enables CDI by default since 28.3.0, so Docker 29 needs no setting
([dockerd reference](https://docs.docker.com/reference/cli/dockerd/)). It reads `/var/run/cdi` and
`/etc/cdi` without any configuration, so the image ships no `daemon.json` drop-in. `docker info` lists the CDI spec
directories; if it does not, the engine is older than 28.3 and needs this in `/etc/docker/daemon.json`:

```json
{ "features": { "cdi": true } }
```

The image does not ship that file as a drop-in because Docker reads only the single file
`/etc/docker/daemon.json`. A file in the image would collide with whatever the Docker sysext (#15) or
`ujust docker-rootless` (#16) write, and it would do nothing on Docker 28.3 and later. It is not needed when
the Docker sysext is absent, and nothing here depends on Docker.

## Secure Boot

### The key

The NVIDIA modules are signed at build time with a **persistent Keel key**, not an ephemeral one. An
ephemeral key per build would give every image a new certificate and every user a new MOK enrollment
after every update. Signing happens in `nvidia/signed-modules.bst` with `sign-file sha512`, the hash
that Dakota's kernel is configured for (`MODULE_SIG_HASH`).

| Item | Value |
| --- | --- |
| Private key | CI secret `KEEL_NVIDIA_SIGNING_KEY` (PEM). Never committed. |
| Certificate | `files/nvidia/signing/keel-nvidia-signing.crt`, committed. RSA 4096, SHA-512, `CA:FALSE`, key usage `digitalSignature`, EKU `codeSigning` and `1.3.6.1.4.1.2312.16.1.2` (the same as akmods' `kmodgenca`). |
| File in the image | **`/usr/share/keel/secure-boot/keel-nvidia-signing.der`** |

uCore ships its key at `/etc/pki/akmods/certs/akmods-ublue.der` because akmods builds on the host.
Keel's modules are built in CI, so the certificate sits under `/usr/share/keel/` and an update replaces it.

Why a MOK works: Dakota's kernel enables `INTEGRITY_MACHINE_KEYRING` and `INTEGRITY_PLATFORM_KEYRING`
(`files/linux/fdsdk-config.sh` in freedesktop-sdk), so a certificate in the MOK list is trusted for
module signatures. Dakota relies on the same mechanism. This was not tested on hardware.

### One-time key setup (maintainer)

```sh
files/nvidia/signing/keygen.sh                 # writes the .crt and private/keel-nvidia-signing.key
git add -f files/nvidia/signing/keel-nvidia-signing.crt
gh secret set KEEL_NVIDIA_SIGNING_KEY < files/nvidia/signing/private/keel-nvidia-signing.key
shred -u files/nvidia/signing/private/keel-nvidia-signing.key    # keep a copy in a password manager
```

The `.crt` is git-ignored on purpose, so that a `--local` test certificate is never committed by
accident; `git add -f` is the deliberate step. Until the `.crt` is committed, `nvidia/mok-cert.bst` and the
image do not build. For a local test build run `keygen.sh --local`; never enroll that certificate on
a machine you care about.

Tracking: issue #37 (key setup, rotation policy, GPU smoke tests).

### Rotation

Rotate only with a two-certificate transition. Modules carry one signature, so an image signed with a new
key loads only on machines that already enrolled the new certificate. Never replace the key in one step.

1. **Transition image.** Generate the new pair. Ship both certificates (add the second `.der` to
   `mok-cert.bst`, for example `keel-nvidia-signing-next.der`), still sign the modules with the old key,
   and announce it. Users run `ujust nvidia-mok` for the new file, or `mokutil --import` by hand.
2. **Wait** until users have had time to update and enroll. There is no telemetry; decide by date.
3. **Switch image.** Sign the modules with the new key (`KEEL_NVIDIA_SIGNING_KEY`, new `.crt`). Ship the new
   certificate under the usual name and drop the old one.
4. Machines that skipped step 1 lose the GPU modules on the update from step 3 (the plain kernel keeps
   booting). They enroll the certificate and reboot.

The `ujust` recipe takes a path, so the second certificate needs no change there.

### Enrolling (user)

```sh
sudo ujust nvidia-mok
# or, by hand:
sudo mokutil --import /usr/share/keel/secure-boot/keel-nvidia-signing.der
```

Choose a one-time password, reboot, pick **Enroll MOK** in the blue MokManager screen, enter the
password. Check afterwards:

```sh
mokutil --test-key /usr/share/keel/secure-boot/keel-nvidia-signing.der   # "is already enrolled"
nvidia-smi
```

With Secure Boot off, no enrollment is needed.

**MOK authorizes modules only.** Until issue #32 (sign `vmlinuz` and ship shim) lands, enrolling the
certificate lets the kernel load the NVIDIA modules, and nothing more. Keel's `vmlinuz` and shim are not
signed with it, so Secure Boot does not yet work end to end for Keel.

### Not solved here: the kernel itself

Dakota's junction builds with `secure_boot_signing` off, so Keel's `vmlinuz` is unsigned and the plain
`oci/keel.bst` image ships no shim chain. MOK enrollment lets the kernel accept the NVIDIA modules; it does
not make firmware boot an unsigned kernel. Booting Keel under Secure Boot needs a signed kernel and a
shim chain from the base image (#3) or the installer (#10), for example by signing `vmlinuz` with the
same Keel key and shipping a shim. That is tracked in issue #32 and is outside this PR. See "Known gaps".

### `ujust nvidia-mok` (#11)

The recipe from PR #25 defaults to `/usr/share/keel/secure-boot/keel-nvidia-signing.der`
(`files/just/60-keel-system.just`, `nvidia_mok_key`; `files/just/lib/keel-nvidia-mok.sh`). `nvidia/mok-cert.bst`
installs exactly that file, and `nvidia/overlay.bst` fails the build if it is missing. The plain image does not
ship it.

## Troubleshooting

| Symptom | Check |
| --- | --- |
| `nvidia-smi`: "couldn't communicate with the NVIDIA driver" | `lsmod \| grep nvidia`; `journalctl -b -u systemd-modules-load`; `dmesg \| grep -i -E 'nvidia\|module verification'` |
| `Key was rejected by service` or `module verification failed` in dmesg | Secure Boot is on and the MOK is not enrolled. Run `ujust nvidia-mok` and reboot. |
| GPU not found, `NVRM: ... requires the GPU System Processor (GSP)` or "not supported by the open kernel modules" | The GPU is older than Turing. Use the plain image. |
| `nouveau` is loaded | `cat /proc/cmdline` must contain `rd.driver.blacklist=nouveau`. After switching from another image, reboot once: bootc applies kargs on the next deployment. |
| `nvidia-ctk cdi list` is empty | `systemctl status nvidia-cdi-refresh.service`. The service is skipped when `modules.dep` lacks `nvidia.ko`. Rerun: `sudo systemctl restart nvidia-cdi-refresh.service`. Debug: put `NVIDIA_CTK_DEBUG=1` in `/etc/nvidia-container-toolkit/nvidia-cdi-refresh.env`. |
| `podman: unresolvable CDI devices nvidia.com/gpu=all` | The specification is missing (see the row above), or you use `sudo podman` and the other user's runtime directory. `ls /var/run/cdi/nvidia.yaml`. |
| `libcuda.so.1` or `libnvidia-ml.so.1` not found | `ldconfig -p \| grep nvidia`. The cache is built into the image; a local `ldconfig` run fixes a host that changed it. |
| Rootless container: permission denied on `/dev/nvidia*` | `ls -l /dev/nvidia*` must be `crw-rw-rw-`. `systemctl status keel-nvidia-device-nodes.service`. |
| First CUDA call takes seconds | `systemctl status nvidia-persistenced.service` |

## How CI builds the image

`.github/workflows/build-nvidia.yml` is the CI lane for `oci/keel-nvidia.bst`
(image `ghcr.io/huntedraven7/keel-nvidia`, x86_64 only). It uses the same
BuildStream project, `just` recipes, keyless cosign signing, SBOM and provenance
flow as the plain image's `build.yml`, with these differences:

- **Triggers:** a push to `testing` or `stable` touching NVIDIA/base files
  (`elements/nvidia/**`, `elements/oci/**`, `elements/keel/**`, `files/nvidia/**`,
  `include/**`, `Containerfile`, `Justfile`, `project.conf`,
  `buildstream-ci.conf`, the workflow itself), or `workflow_dispatch` with
  `push_image` (default true).
- **Target and option:** `oci/keel-nvidia.bst` built with
  `BST_FLAGS="--no-interactive --config /src/buildstream-ci.conf --option image_variant keel-nvidia"`.
  `just build-nvidia` and `just export-nvidia` set the option locally;
  `oci/keel.bst` now refuses `--option image_variant keel-nvidia`, and
  `oci/keel-nvidia.bst` refuses to build without it.
- **Tags:** `ghcr.io/<owner>/keel-nvidia:testing` and `:testing-YYYYMMDD(.N)`
  on `testing`, or `:stable` and `:stable-YYYYMMDD(.N)` on `stable` (the next
  unused `.N` suffix). Pushing uses `bootc-build/push-image`; signing uses
  `bootc-build/sign-and-publish` with identity
  `^https://github\.com/HuntedRaven7/Keel/\.github/workflows/build-nvidia\.yml@refs/heads/(testing|stable)$`,
  followed by `cosign verify` and `gh attestation verify`.
- **Local signing pass:** `nvidia/signed-modules.bst` and everything that depends
  on it (`nvidia/overlay.bst`, `oci/chunkah/keel-nvidia.bst`,
  `oci/keel-nvidia.bst`) build in the same job as the key, as Dakota does:
  1. The secret `KEEL_NVIDIA_SIGNING_KEY` is written with `umask 077` to
     `files/nvidia/signing/private/keel-nvidia-signing.key` (mode 0600), and
     shredded at the end of the job (`if: always()`).
  2. Build with `BST_FLAGS="--no-interactive --config /src/buildstream-ci.conf --option image_variant keel-nvidia"`
     (or `just build-nvidia`). `buildstream-ci.conf` sets `push: false` on every
     remote and `cache-buildtrees: never`.
  3. No remote execution, and no `bst-ci` multirunner job for this target: a
     pushed source, a cached buildtree of a failed build or a remote execution
     input would upload the private key to a CAS.
  4. Export (`just export`), rechunk (`just chunkify`) and lint (`just lint`)
     follow in the same job; the key is deleted afterwards.
- **Static smoke checks** (no GPU runner): `bootc container lint`,
  `nvidia-ctk --version`, `modinfo -F signer` on
  `/usr/lib/modules/*/kernel/drivers/video/nvidia.ko.zst` equals the committed
  certificate's CN, `/usr/lib/bootc/kargs.d/10-nvidia.toml` exists, and
  `/usr/lib/os-release` has `ID=keel`, `IMAGE_ID=keel-nvidia` and the
  `SYSEXT_LEVEL` of `include/keel.yml`. CI has no GPU runner, so it stays static
  (issue #37); a GPU runner test is a separate decision.
- **Manual GPU checks** before a release, on a machine with a Turing or newer GPU, with Secure Boot off and on
  (on: after `ujust nvidia-mok`, and only with a kernel that boots, see #32): `lsmod | grep nvidia`,
  `nvidia-smi`, `nvidia-ctk cdi list`, `podman run --rm --device nvidia.com/gpu=all ubuntu nvidia-smi -L`,
  `modinfo -F signer nvidia`, `mokutil --test-key /usr/share/keel/secure-boot/keel-nvidia-signing.der`,
  `bootc upgrade --check`.
- **Owner prerequisites before the first run:** run `files/nvidia/signing/keygen.sh`,
  commit `files/nvidia/signing/keel-nvidia-signing.crt` with `git add -f`, and
  create the secret (see "One-time key setup"):
  `gh secret set KEEL_NVIDIA_SIGNING_KEY < files/nvidia/signing/private/keel-nvidia-signing.key`.
  Set `KEEL_RUNNER` if the default `ubuntu-26.04` label does not resolve, and
  make the GHCR package `keel-nvidia` public after the first push, as for `keel`.
  The workflow fails early with a clear message when the secret or the committed
  certificate is missing; no key or certificate is committed to the repository.

## Known gaps

- **Secure Boot of the kernel**: Keel's kernel is unsigned, see "Not solved here: the kernel itself" (#32).
- **Signing key setup, rotation and GPU smoke tests** are tracked in #37.
- **Plymouth and simpledrm.** Dakota's kargs add `plymouth.use-simpledrm=1`. Keel has no Plymouth, so they are left out.

## What was and was not validated

Validated, in a scratch copy of this tree with the overlay directories from the PR #24, #25 and #26
branches (not committed), using a throwaway key from `keygen.sh --local`:

- `bst show oci/keel-nvidia.bst` resolves, 553 elements. The kernel element of the driver and of the boot
  layer has one cache key.
- `bst artifact show --deps all oci/keel-nvidia.bst`: 519 of 553 available in the public caches. The 34 others
  are Keel's own elements, Dakota's initramfs and boot layer (their key changes with Keel's os-release), and
  the elements in `elements/nvidia/`. Dakota's driver, toolkit and kernel-module elements are available.
- `bst build oci/keel-nvidia.bst` succeeds. The five modules (`nvidia`, `nvidia-modeset`, `nvidia-drm`,
  `nvidia-uvm`, `nvidia-peermem`; 620.85.02, vermagic 7.3.10) carry the test certificate's common name as
  signer (`modinfo -F signer`, sha512). `modules.dep` lists them with their dependencies, and
  `/etc/ld.so.cache` lists `libcuda.so.1` and `libnvidia-ml.so.1` next to the base's libraries.
  `finalize-overlay` accepts the overlay (147 allowed paths, only `/etc/ld.so.cache` replaced). The output is an
  OCI layout of two layers, the base's 2.3 GB and the overlay's 1.5 GB, 3.8 GB unpacked.
- In the image, loaded into rootless Podman: `bootc container lint` passes (17 checks, 1 skipped);
  `nvidia-smi` loads its libraries and reports that no driver is loaded; `nvidia-ctk` runs;
  `systemd-analyze verify` is clean for the four units; the sysusers file parses; the `modules.dep` pattern
  of upstream's CDI `ExecCondition` matches.
- `shellcheck` on the scripts, `just --fmt --check`, the kargs file as TOML.
- Variant identity (merged with `origin/feat/base-image`, with the overlay directories of the system-config,
  ujust-recipes and installer branches): `bst show oci/keel.bst` and `oci/keel-nvidia.bst` (with the option)
  resolve. `bst build keel/os-release.bst`: the plain output is byte-identical to the output before the
  change (`diff -r --no-dereference`), and with the option only `PRETTY_NAME`, `IMAGE_ID`, `IMAGE_NAME`,
  `IMAGE_REF` and `image-info.json` differ. `ID` and `SYSEXT_LEVEL` are equal. The plain image's cache key for
  `keel/os-release.bst` and its dependents changed (a new environment variable), its content did not.

Not validated:

- `just build-nvidia` and `just export-nvidia` (the `IMAGE_TITLE`/`IMAGE_DESCRIPTION` hand-over and the
  `Containerfile` and rechunk steps), booting the image. The variant identity was checked on
  `keel/os-release.bst` and on `oci/keel-base.bst`'s resolved configuration only, not in a built image, and
  `oci/keel-nvidia.bst` was not rebuilt after the identity change.
- Loading the modules, `nvidia-smi` with a GPU, `nvidia-ctk cdi generate` and any container with a GPU:
  there is no GPU in the build environment.
- MOK enrollment and module loading under Secure Boot, and that the kernel accepts a MOK-enrolled
  certificate for module signatures through the machine keyring.
- Docker with CDI (no Docker sysext yet) and aarch64 (not supported).
