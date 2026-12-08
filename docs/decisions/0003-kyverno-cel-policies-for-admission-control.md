# ADR 0003: Enforce Supply-Chain and Pod Policies With Kyverno (CEL Policies)

## Status

Accepted

## Date

2026-12-06

## Context

CI signs every image and attaches an SBOM, but signatures only protect the
cluster if something refuses unsigned images. A pipeline check alone can be
bypassed by anyone with `kubectl apply`.

Options considered: OPA Gatekeeper, Kyverno, and the built-in
ValidatingAdmissionPolicy.

## Decision

Use **Kyverno 1.20** with its CEL-based policy types:

- `ImageValidatingPolicy`: images must be signed with Sigstore keyless signing
  by this repository's Build or Mirror workflow on `main`, and carry a
  CycloneDX SBOM attestation from the same identity. Tags are rewritten to the
  verified digest.
- `ValidatingPolicy`: images only from the project ECR registry, no `:latest`,
  hardened security contexts, resource requests and memory limits.

Policies are scoped to the `online-boutique` namespace and packaged as a Helm
chart (`policies/kubernetes`) so the registry and signer identity are values.

## Consequences

- Kyverno has native image verification (cosign keyless, Rekor), which
  Gatekeeper and ValidatingAdmissionPolicy lack.
- Kyverno 1.20 removed execution of the legacy `ClusterPolicy` type. Most
  online examples still use it, so the policies are written in the newer
  CEL format.
- `failurePolicy: Fail` means pods in the protected namespace cannot be
  created while Kyverno is unavailable. Dev runs one replica; production
  should run three. An alert (`KyvernoAdmissionUnavailable`) covers this.
- Policies are unit-tested with `kyverno test` in CI, and the Helm chart is
  checked against them on every change.
