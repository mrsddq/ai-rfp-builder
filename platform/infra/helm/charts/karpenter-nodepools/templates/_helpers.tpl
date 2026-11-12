{{/*
Common labels applied to every rendered EC2NodeClass and NodePool.
*/}}
{{- define "karpenter-nodepools.labels" -}}
app.kubernetes.io/managed-by: Helm
app.kubernetes.io/name: {{ .Chart.Name }}
helm.sh/chart: {{ .Chart.Name }}-{{ .Chart.Version }}
{{- with .Values.commonLabels }}
{{ toYaml . }}
{{- end }}
{{- end -}}
