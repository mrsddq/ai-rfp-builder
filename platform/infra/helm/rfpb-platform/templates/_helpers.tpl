{{/*
Expand the name of the chart.
*/}}
{{- define "rfpb-platform.name" -}}
{{- default .Chart.Name .Values.nameOverride | trunc 63 | trimSuffix "-" }}
{{- end }}

{{/*
Create a default fully qualified app name.
*/}}
{{- define "rfpb-platform.fullname" -}}
{{- if .Values.fullnameOverride | default "" }}
{{- .Values.fullnameOverride | trunc 63 | trimSuffix "-" }}
{{- else }}
{{- $name := default .Chart.Name .Values.nameOverride }}
{{- if contains $name .Release.Name }}
{{- .Release.Name | trunc 63 | trimSuffix "-" }}
{{- else }}
{{- printf "%s-%s" .Release.Name $name | trunc 63 | trimSuffix "-" }}
{{- end }}
{{- end }}
{{- end }}

{{/*
Create chart name and version as used by the chart label.
*/}}
{{- define "rfpb-platform.chart" -}}
{{- printf "%s-%s" .Chart.Name .Chart.AppVersion | replace "+" "_" | trunc 63 | trimSuffix "-" }}
{{- end }}

{{/*
Common labels
*/}}
{{- define "rfpb-platform.labels" -}}
helm.sh/chart: {{ include "rfpb-platform.chart" . }}
{{ include "rfpb-platform.selectorLabels" . }}
{{- if .Chart.AppVersion }}
app.kubernetes.io/version: {{ .Chart.AppVersion | quote }}
{{- end }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
{{ range $key, $value := .Values.commonLabels }}
{{ $key }}: {{ $value | quote }}
{{- end }}
{{- end }}

{{/*
Selector labels
*/}}
{{- define "rfpb-platform.selectorLabels" -}}
app.kubernetes.io/name: {{ include "rfpb-platform.name" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
{{- end }}

{{/*
Create the name of the service account to use
*/}}
{{- define "rfpb-platform.serviceAccountName" -}}
{{- if .Values.serviceAccount.create }}
{{- default (include "rfpb-platform.fullname" .) .Values.serviceAccount.name }}
{{- else }}
{{- default "default" .Values.serviceAccount.name }}
{{- end }}
{{- end }}

{{/*
Build DATABASE_URL from secret fields
*/}}
{{- define "rfpb-platform.databaseUrl" -}}
postgresql+asyncpg://$(DB_USER):$(DB_PASSWORD)@{{ .Values.externals.postgres.host }}:{{ .Values.externals.postgres.port }}/{{ .Values.externals.postgres.database }}
{{- end }}

{{/*
Image pull secret reference
*/}}
{{- define "rfpb-platform.imagePullSecrets" -}}
{{- if .Values.image.pullSecrets }}
imagePullSecrets:
{{- range .Values.image.pullSecrets }}
  - name: {{ . }}
{{- end }}
{{- end }}
{{- end }}
