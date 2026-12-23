{{/* vim: set filetype=mustache: */}}
{{/*
Expand the name of the chart.
*/}}
{{- define "mammatus.name" -}}
{{- default .Chart.Name .Values.nameOverride | trunc 63 | trimSuffix "-" -}}
{{- end -}}

{{/*
Create a default fully qualified app name.
We truncate at 63 chars because some Kubernetes name fields are limited to this (by the DNS naming spec).
If release name contains chart name it will be used as a full name.
*/}}
{{- define "mammatus.fullname" -}}
{{- if .Values.fullnameOverride -}}
{{- .Values.fullnameOverride | trunc 63 | trimSuffix "-" -}}
{{- else -}}
{{- $name := default .Chart.Name .Values.nameOverride -}}
{{- if contains $name .Release.Name -}}
{{- .Release.Name | trunc 63 | trimSuffix "-" -}}
{{- else -}}
{{- printf "%s-%s" .Release.Name $name | trunc 63 | trimSuffix "-" -}}
{{- end -}}
{{- end -}}
{{- end -}}

{{/*
Create chart name and version as used by the chart label.
*/}}
{{- define "mammatus.chart" -}}
{{- printf "%s-%s" .Chart.Name .Chart.Version | replace "+" "_" | trunc 63 | trimSuffix "-" -}}
{{- end -}}

{{/*
Common labels
*/}}
{{- define "mammatus.labels" -}}
helm.sh/chart: {{ include "mammatus.chart" . }}
{{ include "mammatus.selectorLabels" . }}
{{- if .Chart.AppVersion }}
app.kubernetes.io/version: {{ .Chart.AppVersion | quote }}
{{- end }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
{{- end -}}

{{/*
Selector labels
*/}}
{{- define "mammatus.selectorLabels" -}}
app.kubernetes.io/name: {{ include "mammatus.name" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
{{- end -}}

{{/*
Create the name of the service account to use
*/}}
{{- define "mammatus.serviceAccountName" -}}
{{- if .Values.serviceAccount.create -}}
    {{ default (include "mammatus.fullname" .) .Values.serviceAccount.name }}
{{- else -}}
    {{ default "default" .Values.serviceAccount.name }}
{{- end -}}
{{- end -}}

{{/*
Returns "true" when the deployment addOns include a KEDA ScaledObject.
*/}}
{{- define "mammatus.deployment.hasKeda" -}}
{{- $hasKeda := false -}}
{{- range .addOns -}}
{{- if and (eq .type "deployment") (eq .helper "mammatus.keda.deployment") -}}
{{- $hasKeda = true -}}
{{- end -}}
{{- end -}}
{{- ternary "true" "false" $hasKeda -}}
{{- end -}}

{{/*
Returns the configured minimum replica count for a deployment.
*/}}
{{- define "mammatus.deployment.minReplicas" -}}
{{- $min := .deployment.replicas | default 1 -}}
{{- with index .Values.autoscaling .deployment.name -}}
{{- $min = .minReplicas -}}
{{- end -}}
{{- range .deployment.addOns -}}
{{- if and (eq .type "deployment") (eq .helper "mammatus.keda.deployment") -}}
{{- $min = .arguments.minReplicaCount -}}
{{- end -}}
{{- end -}}
{{- $min -}}
{{- end -}}

{{/*
Returns "true" or "false". Per-deployment podDisruptionBudget.enabled overrides the global toggle.
*/}}
{{- define "mammatus.deployment.pdbEnabled" -}}
{{- $deployment := .deployment -}}
{{- $values := .Values -}}
{{- $globalEnabled := false -}}
{{- if and $values.podDisruptionBudget (hasKey $values.podDisruptionBudget "enabled") -}}
{{- $globalEnabled = $values.podDisruptionBudget.enabled -}}
{{- end -}}
{{- if and $deployment.podDisruptionBudget (hasKey $deployment.podDisruptionBudget "enabled") -}}
{{- ternary "true" "false" $deployment.podDisruptionBudget.enabled -}}
{{- else -}}
{{- ternary "true" "false" $globalEnabled -}}
{{- end -}}
{{- end -}}

{{/*
Returns "true" when minAvailable is configured globally or on the deployment.
*/}}
{{- define "mammatus.deployment.pdbUsesMinAvailable" -}}
{{- $deployment := .deployment -}}
{{- $values := .Values -}}
{{- if and $deployment.podDisruptionBudget (hasKey $deployment.podDisruptionBudget "minAvailable") -}}
true
{{- else if and $values.podDisruptionBudget (hasKey $values.podDisruptionBudget "minAvailable") -}}
true
{{- else -}}
false
{{- end -}}
{{- end -}}

{{/*
Returns minAvailable for a deployment PDB when configured.
*/}}
{{- define "mammatus.deployment.pdbMinAvailable" -}}
{{- $deployment := .deployment -}}
{{- $values := .Values -}}
{{- if and $deployment.podDisruptionBudget (hasKey $deployment.podDisruptionBudget "minAvailable") -}}
{{- $deployment.podDisruptionBudget.minAvailable -}}
{{- else if and $values.podDisruptionBudget (hasKey $values.podDisruptionBudget "minAvailable") -}}
{{- $values.podDisruptionBudget.minAvailable -}}
{{- end -}}
{{- end -}}

{{/*
Returns maxUnavailable for a deployment PDB when minAvailable is not configured.
*/}}
{{- define "mammatus.deployment.pdbMaxUnavailable" -}}
{{- $deployment := .deployment -}}
{{- $values := .Values -}}
{{- if and $deployment.podDisruptionBudget (hasKey $deployment.podDisruptionBudget "maxUnavailable") -}}
{{- $deployment.podDisruptionBudget.maxUnavailable -}}
{{- else if and $values.podDisruptionBudget (hasKey $values.podDisruptionBudget "maxUnavailable") -}}
{{- $values.podDisruptionBudget.maxUnavailable -}}
{{- else -}}
1
{{- end -}}
{{- end -}}

{{/*
Returns unhealthyPodEvictionPolicy for a deployment PDB, or nothing when it's empty or not configured.
*/}}
{{- define "mammatus.deployment.pdbUnhealthyPodEvictionPolicy" -}}
{{- $deployment := .deployment -}}
{{- $values := .Values -}}
{{- if and $deployment.podDisruptionBudget (hasKey $deployment.podDisruptionBudget "unhealthyPodEvictionPolicy") -}}
{{- $deployment.podDisruptionBudget.unhealthyPodEvictionPolicy -}}
{{- else if and $values.podDisruptionBudget (hasKey $values.podDisruptionBudget "unhealthyPodEvictionPolicy") -}}
{{- $values.podDisruptionBudget.unhealthyPodEvictionPolicy -}}
{{- end -}}
{{- end -}}

{{/*
Returns the topology spread constraints for a deployment: its own when it has an entry by name, otherwise the defaults.
Constraints without a labelSelector get the deployment's selector labels.
*/}}
{{- define "mammatus.deployment.topologySpreadConstraints" -}}
{{- $name := .deployment.name -}}
{{- $constraints := .Values.defaultTopologySpreadConstraints -}}
{{- $own := index (.Values.topologySpreadConstraints | default dict) $name -}}
{{- if not (kindIs "invalid" $own) -}}
{{- $constraints = $own -}}
{{- end -}}
{{- range $constraints }}
{{ toYaml (list .) }}
  {{- if not (hasKey . "labelSelector") }}
  labelSelector:
    matchLabels:
      app.kubernetes.io/name: {{ include "mammatus.name" $ }}
      app.kubernetes.io/instance: {{ $name }}
  {{- end }}
{{- end }}
{{- end -}}
