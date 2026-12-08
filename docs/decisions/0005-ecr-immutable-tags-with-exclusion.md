# ADR 0005: Immutable ECR Tags, Excluding Cosign Artifact Tags

## Status

Accepted

## Date

2026-12-06

## Context

Image tags should be immutable: a tag such as a git SHA must always mean the
same image.

cosign stores signatures and attestations as tags derived from the image
digest (`sha256-<digest>.sig`, `.att`). Attaching an SBOM after signing
updates the `.att` tag, which a fully immutable repository rejects.

## Decision

Use `image_tag_mutability = "IMMUTABLE_WITH_EXCLUSION"` with a wildcard
exclusion for `sha256-*`.

## Consequences

- Release tags can never be overwritten.
- Signature and attestation tags can be updated by the pipeline.
- checkov (CKV_AWS_51) and Semgrep flag the setting as mutable; both are
  suppressed inline with this reasoning.
- The lifecycle policy counts all tags, so it keeps 90 (about 30 releases of
  image + signature + attestation).
