{{/* Namespace selector shared by every policy. */}}
{{- define "policies.namespaceSelector" -}}
namespaceSelector:
  matchExpressions:
    - key: kubernetes.io/metadata.name
      operator: In
      values:
        {{- toYaml .Values.namespaces | nindent 8 }}
{{- end -}}

{{/* Pods, plus the controllers that create them (autogen), so a bad
     Deployment is rejected up front instead of failing at pod creation. */}}
{{- define "policies.autogen" -}}
autogen:
  podControllers:
    controllers:
      - deployments
      - statefulsets
      - daemonsets
      - jobs
      - cronjobs
{{- end -}}

{{/* All containers of a pod, including init and ephemeral containers. */}}
{{- define "policies.allContainersVar" -}}
- name: allContainers
  expression: >-
    object.spec.containers
    + (has(object.spec.initContainers) ? object.spec.initContainers : [])
    + (has(object.spec.ephemeralContainers) ? object.spec.ephemeralContainers : [])
{{- end -}}

{{/* The admission action for validating policies. */}}
{{- define "policies.actions" -}}
validationActions:
  {{- if eq .Values.failureAction "Enforce" }}
  - Deny
  {{- else }}
  - Audit
  {{- end }}
{{- end -}}
