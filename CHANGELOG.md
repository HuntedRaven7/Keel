# Changelog

All notable changes to Keel are recorded here. Format: [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

## [Unreleased]

### Added

- `AGENTS.md`, agent skills in `.agents/skills/`, architecture docs, ADRs 0001-0004 and proposed ADRs 0005-0007 (#13).
- Docs follow-up: `testing` branch model, `:stable` as a copy, `keel-` sysext naming, ADRs 0005 (Accepted), 0008, 0009 and a decisions log (#13).
- `docs-check` workflow that warns when code changes have no docs or changelog change (#13).
- Repo foundations: README, CONTRIBUTING, CODE_OF_CONDUCT, SECURITY, issue and PR templates, and PR title check workflow (#22).
- System config overlays in `files/{hardware,network,userland}/` plus hardware, network and userland docs (#24).
- `ujust` recipes and `files/just/lib/` helpers for sysexts, firewall, brew and updates, with `tests/ujust` (#25).
- Dakota + BuildStream base image (`elements/dakota.bst`, `oci/keel.bst`), `Justfile`, `Containerfile` and `docs/base-image.md` (#27).
- k3s and kubeadm Kubernetes sysext elements and `docs/sysexts-kubernetes.md` (#28).
- Sysext build tooling, release/variables includes, and Docker, Tailscale and NetBird sysext elements (#29).
- CI pipelines for build, signing, promotion, sysexts, cleanup and lint, plus `scripts/ci/check-pins.sh` and `docs/ci-pipeline.md` (#30).
- `keel-nvidia` image variant with signed open kernel modules, NVIDIA Container Toolkit and `docs/nvidia.md` (#31).
- `socat`, `conntrack-tools` and `ethtool` BuildStream elements (#39).

### Changed

- Installation moved out of tree to debknife (https://github.com/HuntedRaven7/debknife); no in-repo installer or first-user service (ADR 0007, #10).
- Added `just iso [IMAGE_REF]` to pull a Keel image and build a debknife live ISO with an optional unattended preseed (#27).

### Fixed

- Fix Renovate regex managers and group the bst-ci and bst2 pins (#1).
- Correct stable promotion wording to a digest copy, fix ADR 0002/0009 metadata and status vocabulary, recognize `AGENTS.md` and `.agents/skills/*` as docs in `docs-check`, and update the base-image skill for PR #27 (#22, #23).
