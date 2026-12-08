# ADR 0006: Bootstrap Argo CD With a Script, Then Manage Everything From Git

## Status

Accepted

## Date

2026-12-07

## Context

Argo CD itself has to be installed before it can install anything else.

Installing it from Terraform (helm and kubernetes providers) couples the AWS
infrastructure state to the cluster's API, which creates provider ordering
problems when the cluster is created or replaced in the same apply.

## Decision

- Terraform creates only AWS resources.
- `scripts/bootstrap-argocd.sh` installs Argo CD once with a pinned chart and
  applies a single root Application.
- The root Application uses the **app-of-apps** pattern: every platform
  component and the application are Argo CD Applications in
  `gitops/applications/dev`, ordered with sync waves (storage and monitoring,
  then Kyverno, then policies, then the app).
- CI never talks to the cluster. It commits new image digests to
  `values-dev.yaml`, and Argo CD deploys them.

## Consequences

- The cluster has no inbound credentials from CI; Git is the only way in.
- Every running version is visible in Git history, and a rollback is a revert.
- One manual step per new cluster (`make bootstrap-argocd`).
- Automated sync with self-heal means manual `kubectl` changes are reverted.
