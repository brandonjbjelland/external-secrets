{{/*
Expand the name of the chart.
*/}}
{{- define "external-secrets-gcp-infra.name" -}}
{{- default .Chart.Name .Values.nameOverride | trunc 63 | trimSuffix "-" }}
{{- end }}

{{- define "external-secrets-gcp-infra.fullname" -}}
{{- if .Values.fullnameOverride }}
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

{{- define "external-secrets-gcp-infra.namespace" -}}
{{- default .Release.Namespace .Values.namespaceOverride }}
{{- end }}

{{/*
Common labels
*/}}
{{- define "external-secrets-gcp-infra.labels" -}}
helm.sh/chart: {{ printf "%s-%s" .Chart.Name .Chart.Version | replace "+" "_" | trunc 63 | trimSuffix "-" }}
app.kubernetes.io/name: {{ include "external-secrets-gcp-infra.name" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
{{- with .Values.commonLabels }}
{{ toYaml . }}
{{- end }}
{{- end }}

{{/*
The IAM principal identifier that mode direct grants access to. The workload
identity pool belongs to the cluster's project: another project than projectId
needs both its ID and its number, so the two never come from different projects.
*/}}
{{- define "external-secrets-gcp-infra.principal" -}}
{{- $type := .Values.principal.type }}
{{- $pool := .Values.workloadIdentityPool }}
{{- if and $pool.projectId (not $pool.projectNumber) (ne $pool.projectId .Values.projectId) }}
{{- fail "workloadIdentityPool.projectNumber is required with workloadIdentityPool.projectId" }}
{{- end }}
{{- $project := default .Values.projectId $pool.projectId }}
{{- /* An unquoted number in a values file is a float, which would print as 1.2e+11. */}}
{{- $number := int64 (required "projectNumber is required when mode is direct" (default .Values.projectNumber $pool.projectNumber)) }}
{{- $poolName := printf "iam.googleapis.com/projects/%d/locations/global/workloadIdentityPools/%s.svc.id.goog" $number $project }}
{{- if eq $type "serviceAccount" }}
{{- printf "principal://%s/subject/ns/%s/sa/%s" $poolName .Values.kubernetesServiceAccount.namespace .Values.kubernetesServiceAccount.name }}
{{- else if eq $type "serviceAccountUid" }}
{{- printf "principal://%s/kubernetes.serviceaccount.uid/%s" $poolName (required "principal.serviceAccountUid is required with principal.type serviceAccountUid" .Values.principal.serviceAccountUid) }}
{{- else if eq $type "namespace" }}
{{- printf "principalSet://%s/namespace/%s" $poolName .Values.kubernetesServiceAccount.namespace }}
{{- else if eq $type "cluster" }}
{{- $cluster := .Values.principal.cluster }}
{{- if not (and $cluster.location $cluster.name) }}
{{- fail "principal.cluster.location and principal.cluster.name are required with principal.type cluster" }}
{{- end }}
{{- printf "principalSet://%s/kubernetes.cluster/https://container.googleapis.com/v1/projects/%s/locations/%s/clusters/%s" $poolName $project $cluster.location $cluster.name }}
{{- else }}
{{- fail (printf "principal.type must be serviceAccount, serviceAccountUid, namespace or cluster, not %q" $type) }}
{{- end }}
{{- end }}
