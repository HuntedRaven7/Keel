# 0003. NVIDIA is a separate image, not a sysext

- Status: Accepted
- Issue: #7

## Context

NVIDIA kernel modules must match the exact kernel.

## Decision

Publish `ghcr.io/huntedraven7/keel-nvidia` as a separate image, using open kernel modules (Turing and newer). It uses the same CI, signing and promotion flow as the base image. Includes the NVIDIA container toolkit with CDI, and MOK enrollment docs and a `ujust` helper for Secure Boot.

## Consequences

Two images to build and test. No kernel-module mismatch between sysext and host.
