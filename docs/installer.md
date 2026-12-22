# Keel installer

Refs issue #10. Status: first implementation, partly unverified (see the end).

## Decision: Butterknife vs bootc-image-builder

Butterknife (https://justaguy.dev/drew/butterknife, version 0.5.1) is a Python/urwid installer for
Debian 13. It builds its ISO with `debootstrap` and `grub-mkrescue`, installs with `apt`,
and creates users with `useradd` inside a chroot. It has no notion of OCI or bootc images.
Its README says GPL-2.0, and the repository has no LICENSE file. GPL-2.0-only code cannot be
combined into an Apache-2.0 project, so Keel does not copy or vendor it.

Decision: **Keel's installer is an original implementation** that borrows Butterknife's
flow (pick disk and filesystem, create the first user, install, reboot) and credits it
(`installer/NOTICE`). Under the hood it uses `bootc install to-disk`, which works for any bootc image,
including a BuildStream-built one with no RPM tooling.

Fallback and ISO route: `image-builder` (the successor to `bootc-image-builder`, osbuild).
Its `anaconda-iso` type needs an RPM-based image, which the Dakota/freedesktop-sdk base is not.
Its `generic-iso` type has a documented contract (kernel in `/usr/lib/modules`, `dracut-live`
in the initramfs, shim and grub EFI binaries, `xorriso`, `mksquashfs`). `installer/build.sh iso` calls it.
Whether the Dakota base meets that contract is open.

## Layout

| Path | Purpose |
| --- | --- |
| `installer/build.sh` | Builds `qcow2` (test disk) and `iso`. |
| `installer/bin/keel-install` | Installs to a real disk from a live system or host. |
| `installer/lib/provision.sh` | Validation and first-user hand-off, shared. |
| `installer/firstboot/` | Service and script that create the user on first boot, plus a Containerfile layer. |
| `installer/config/` | Defaults (`defaults.env`) and the documented disk layout (`disk-layout.json`). |
| `installer/justfile` | `just -f installer/justfile qcow2 USER KEYFILE`, `iso`, `check`, `smoke`. |
| `tests/installer/` | `static.sh` and `smoke-qcow2.sh`. |

## Image reference

All entry points take `--image REF`. The default is `ghcr.io/huntedraven7/keel:testing`
(also settable with `KEEL_IMAGE`). The image is not published yet, so pass a local
reference (`localhost/keel:dev`) until it is.

## First user

`bootc install` does not create accounts, so the installer writes a hand-off directory
into the new system's `/var` (`/var/lib/keel/first-user/{name,groups,password-hash,authorized_keys}`,
mode 0600) and `keel-first-user.service` creates the account on the first boot, then deletes the directory.

- Credentials are files: `--ssh-key-file` (public keys) and/or `--password-hash-file`
  (a crypt hash, for example `openssl passwd -6 > hash`). Plaintext password arguments do not exist.
  The hash file is validated to look like a hash.
- `keel-install` with no credentials prompts for a password without echo and hashes it
  in memory. The password is never printed, logged or written in clear.
- The first user is added to `wheel`. The root account is left locked.
- Requirement on the image: it must ship `installer/firstboot/keel-first-user{,.service}`
  (to `/usr/libexec` and `/usr/lib/systemd/system`, enabled) and `useradd`, `chpasswd`,
  `sshd`. Until the main image build does that, `--with-firstboot` layers them on with
  `installer/firstboot/Containerfile`. The qcow2 test build uses this layer.

## Filesystem

XFS is the default. `--fs btrfs` selects Btrfs. Both are passed to `bootc install --filesystem`.
Anything else is rejected.

## Build locally

```bash
ssh-keygen -t ed25519 -N '' -f /tmp/keel-test
# qcow2 (needs root, podman, qemu-img; the image must be in root's podman storage)
just -f installer/justfile qcow2 keel /tmp/keel-test.pub
# or: sudo installer/build.sh qcow2 --image localhost/keel:dev --user keel \
#       --ssh-key-file /tmp/keel-test.pub --with-firstboot --fs xfs
# ISO (needs image-builder from osbuild)
just -f installer/justfile iso
# Boot test (skips cleanly without /dev/kvm or qemu)
tests/installer/smoke-qcow2.sh out/keel-xfs.qcow2 keel /tmp/keel-test
```

Outputs land in `./out`: `keel-xfs.qcow2` and the ISO that `image-builder` writes.

## Tests

- `tests/installer/static.sh`: `bash -n`, shellcheck (if installed), config checks, no
  plaintext-password options, workflow SHA pinning, smoke script skip path.
  CI runs it in `.github/workflows/lint-installer.yml`.
- `tests/installer/smoke-qcow2.sh`: boots the qcow2 on an overlay with QEMU/KVM, waits
  for SSH as the first user, checks that `/var` has the expected filesystem and that `bootc status` works.
  Without `/dev/kvm` or qemu it prints `SKIP` and exits 0. Set `KEEL_SMOKE_REQUIRED=1` to fail instead.

## How CI will call it

```bash
sudo installer/build.sh qcow2 --image "$IMAGE" --user keel --ssh-key-file ci.pub --with-firstboot --out out
installer/build.sh iso --image "$IMAGE" --out out
KEEL_SMOKE_REQUIRED=1 tests/installer/smoke-qcow2.sh out/keel-xfs.qcow2 keel ci_key
```

The CI key pair is generated per run. GitHub-hosted Ubuntu runners expose `/dev/kvm`.
Run the xfs and btrfs variants in a matrix.

## Unverified

The qcow2 build, the ISO build, `keel-install` on a real disk and the boot smoke test
have not been run, because no Keel image exists yet and the builds need root. Only
static checks and the helper functions were exercised.
