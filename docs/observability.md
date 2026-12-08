# Observability

`kube-prometheus-stack` (Prometheus, Alertmanager, Grafana, kube-state-metrics,
node-exporter) is installed by Argo CD in the `monitoring` namespace, with
20 GiB of encrypted gp3 storage for Prometheus and 3-day retention in dev.

## Access

```bash
kubectl -n monitoring port-forward svc/kube-prometheus-stack-grafana 3000:80
kubectl -n monitoring get secret kube-prometheus-stack-grafana \
  -o jsonpath='{.data.admin-password}' | base64 -d; echo
```

Built-in dashboards cover nodes, pods, workloads and namespaces. Filter by
`namespace=online-boutique`.

## Alerts

The chart's default rules cover the generic cases (`KubePodCrashLooping`,
`KubeDeploymentReplicasMismatch`, node pressure, and so on). Project-specific
rules live in `gitops/platform/observability/rules/online-boutique.yaml`:

| Alert | Fires when | Why it matters |
| --- | --- | --- |
| `OnlineBoutiqueFrontendDown` | No available frontend pods for 2 min | Customers cannot reach the shop |
| `OnlineBoutiqueServiceDegraded` | Any service below desired replicas for 10 min | Often a pod rejected by Kyverno or failing readiness |
| `OnlineBoutiqueFrontendAtMaxReplicas` | Frontend HPA pinned at max for 15 min | Traffic exceeds autoscaling headroom |
| `KyvernoAdmissionUnavailable` | Kyverno admission metrics missing for 5 min | With `failurePolicy: Fail`, new pods are blocked |

Kyverno's admission controller exposes metrics through a ServiceMonitor, so
admission decisions are visible in Prometheus (`kyverno_admission_requests_total`).

Alertmanager has no receivers configured in dev. Add a Slack or email
receiver in `gitops/platform/observability/values-dev.yaml` to get notified.
