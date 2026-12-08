SHELL := /usr/bin/env bash
.DEFAULT_GOAL := help

DEV_DIR     := infrastructure/environments/dev
AWS_REGION  := ca-central-1
CLUSTER     := gitops-dev-eks
CHART_DIR   := helm/online-boutique
POLICY_DIR  := policies/kubernetes

.PHONY: help
help: ## Show this help
	@grep -E '^[a-zA-Z_-]+:.*?## ' $(MAKEFILE_LIST) | awk 'BEGIN {FS = ":.*?## "}; {printf "  \033[36m%-18s\033[0m %s\n", $$1, $$2}'

# ---------------------------------------------------------------- AWS setup

.PHONY: bootstrap-state
bootstrap-state: ## One time per AWS account: create the Terraform state bucket
	scripts/bootstrap-state.sh

.PHONY: init
init: ## terraform init for dev
	terraform -chdir=$(DEV_DIR) init -reconfigure

.PHONY: plan
plan: ## terraform plan for dev (read-only)
	terraform -chdir=$(DEV_DIR) plan -out=tfplan

.PHONY: apply
apply: ## Apply the saved dev plan (creates billable resources)
	terraform -chdir=$(DEV_DIR) apply tfplan

.PHONY: kubeconfig
kubeconfig: ## Add the dev cluster to ~/.kube/config
	aws eks update-kubeconfig --region $(AWS_REGION) --name $(CLUSTER)

.PHONY: bootstrap-argocd
bootstrap-argocd: ## Install Argo CD and hand the cluster over to GitOps
	scripts/bootstrap-argocd.sh

.PHONY: destroy
destroy: ## Tear down dev (removes Argo CD apps first so AWS load balancers are deleted)
	-kubectl -n argocd delete application root-dev --wait=true --timeout=10m
	-kubectl delete ingress --all -A --timeout=5m
	terraform -chdir=$(DEV_DIR) destroy

# ---------------------------------------------------------------- checks

.PHONY: fmt
fmt: ## Format Terraform
	terraform fmt -recursive infrastructure

.PHONY: lint
lint: ## Terraform validate, Helm lint and policy tests
	terraform fmt -recursive -check infrastructure
	terraform -chdir=$(DEV_DIR) init -backend=false -input=false >/dev/null
	terraform -chdir=$(DEV_DIR) validate
	helm lint $(CHART_DIR) -f $(CHART_DIR)/ci/test-values.yaml
	helm lint $(POLICY_DIR) -f $(POLICY_DIR)/tests/values-test.yaml
	$(MAKE) policy-test

.PHONY: policy-test
policy-test: ## Run Kyverno policy tests and check the chart passes every policy
	mkdir -p $(POLICY_DIR)/tests/.rendered
	helm template p $(POLICY_DIR) -f $(POLICY_DIR)/tests/values-test.yaml \
	  --show-only templates/restrict-registries.yaml \
	  --show-only templates/pod-hardening.yaml > $(POLICY_DIR)/tests/.rendered/policies.yaml
	kyverno test $(POLICY_DIR)/tests
	helm template online-boutique $(CHART_DIR) -f $(CHART_DIR)/ci/test-values.yaml -n online-boutique \
	  > $(POLICY_DIR)/tests/.rendered/chart.yaml
	kyverno apply $(POLICY_DIR)/tests/.rendered/policies.yaml --resource $(POLICY_DIR)/tests/.rendered/chart.yaml

.PHONY: shop-url
shop-url: ## Print the storefront URL
	@echo "http://$$(kubectl -n online-boutique get ingress frontend -o jsonpath='{.status.loadBalancer.ingress[0].hostname}')"
