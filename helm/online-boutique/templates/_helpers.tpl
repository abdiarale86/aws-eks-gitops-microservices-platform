{{/*
Common labels.
*/}}
{{- define "ob.labels" -}}
app.kubernetes.io/part-of: online-boutique
app.kubernetes.io/managed-by: {{ .Release.Service }}
helm.sh/chart: {{ .Chart.Name }}-{{ .Chart.Version }}
{{- end -}}

{{/*
Image reference: <registry>/<name>[:tag][@digest].
Fails rendering if neither a tag nor a digest is set, so a missing build is
caught by Argo CD instead of producing pods stuck in ImagePullBackOff.
Usage: include "ob.image" (dict "root" $ "name" "frontend" "image" $svc.image)
*/}}
{{- define "ob.image" -}}
{{- $registry := required "global.imageRegistry must be set (for example 123456789012.dkr.ecr.ca-central-1.amazonaws.com/online-boutique)" .root.Values.global.imageRegistry -}}
{{- if and (not .image.tag) (not .image.digest) -}}
{{- fail (printf "%s: image.tag or image.digest must be set. Run the Build workflow to publish and sign images first." .name) -}}
{{- end -}}
{{- $registry }}/{{ .image.name }}
{{- if .image.tag }}:{{ .image.tag }}{{ end }}
{{- if .image.digest }}@{{ .image.digest }}{{ end }}
{{- end -}}

{{/*
Probe block for a service. grpc uses the Kubernetes native gRPC health probe.
*/}}
{{- define "ob.probe" -}}
{{- $p := .svc.probe | default dict -}}
{{- if eq ($p.type | default "grpc") "http" }}
httpGet:
  path: {{ $p.path | default "/" }}
  port: {{ .svc.port }}
  httpHeaders:
    # The frontend creates a session per request; a fixed cookie avoids that.
    - name: Cookie
      value: shop_session-id=x-health-probe
{{- else }}
grpc:
  port: {{ .svc.port }}
{{- end }}
initialDelaySeconds: {{ $p.initialDelaySeconds | default 5 }}
periodSeconds: {{ $p.periodSeconds | default 10 }}
timeoutSeconds: {{ $p.timeoutSeconds | default 3 }}
{{- end -}}
