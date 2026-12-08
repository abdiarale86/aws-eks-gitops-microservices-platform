# ADR 0002: Use EKS Pod Identity Instead of IRSA, and Block IMDS From Pods

## Status

Accepted

## Date

2026-12-06

## Context

Three cluster components need AWS permissions: the AWS Load Balancer
Controller, the EBS CSI driver and Kyverno (to read signatures from ECR).

By default any pod can call the EC2 instance metadata service (IMDS) and
borrow the node's IAM role, which means every workload gets the union of all
node permissions.

The two ways to give a pod its own role are IAM Roles for Service Accounts
(IRSA) and EKS Pod Identity.

## Decision

- Use **EKS Pod Identity** for every workload that needs AWS access.
- Launch nodes with **IMDSv2 required and a hop limit of 1**, so pods cannot
  reach IMDS at all.

## Consequences

- One role per service account, created and associated in Terraform
  (`modules/eks-addons`). No OIDC provider per cluster, and trust policies do
  not embed the cluster's OIDC URL, so roles survive cluster replacement.
- Pods that need AWS must be explicitly granted it; forgetting results in an
  access error, not silent over-permission.
- Controllers that normally discover their VPC or region through IMDS must be
  told explicitly. The Load Balancer Controller is configured with `region`
  and `vpcTags`.
