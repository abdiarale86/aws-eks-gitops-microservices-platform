# ADR 0004: Keyless Image Signing With SBOM Attestations

## Status

Accepted

## Date

2026-12-06

## Context

The cluster must be able to prove that an image was built by this
repository's pipeline from `main`, and know what is inside it.

Key-based signing requires storing and rotating a private key, and a leaked
key lets anyone produce "trusted" images.

## Decision

- Sign with **Sigstore cosign keyless signing**. The GitHub Actions OIDC
  token proves the workflow's identity to Fulcio, which issues a short-lived
  certificate; the signature is recorded in the Rekor transparency log.
- Generate a **CycloneDX SBOM with Syft** and attach it as a signed
  attestation (`cosign attest --type cyclonedx`).
- Verify both in CI immediately after signing, using the same identity rules
  the cluster enforces.
- Third-party images (redis) are **mirrored into ECR by digest** and signed by
  the Mirror workflow, so the cluster never pulls from Docker Hub.

## Consequences

- No signing keys exist anywhere to leak or rotate.
- The trusted identity is precise: workflow file + `refs/heads/main` + this
  repository. A fork or a feature branch cannot produce an admissible image.
- Signing depends on the public Sigstore services (Fulcio, Rekor) being
  available.
- cosign v2 is pinned: it stores signatures as `sha256-<digest>.sig` tags,
  which is the format Kyverno verifies. See ADR 0005 for the ECR impact.
