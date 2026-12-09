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
Annotations of a Config Connector resource
*/}}
{{- define "external-secrets-gcp-infra.annotations" -}}
{{- $annotations := dict }}
{{- if .Values.configConnector.projectAnnotation }}
{{- $_ := set $annotations "cnrm.cloud.google.com/project-id" (include "external-secrets-gcp-infra.projectId" .) }}
{{- end }}
{{- with merge $annotations .Values.commonAnnotations -}}
annotations:
  {{- toYaml . | nindent 2 }}
{{- end }}
{{- end }}

{{- define "external-secrets-gcp-infra.projectId" -}}
{{- required "projectId is required" .Values.projectId }}
{{- end }}

{{- define "external-secrets-gcp-infra.poolProjectId" -}}
{{- default (include "external-secrets-gcp-infra.projectId" .) .Values.workloadIdentityPool.projectId }}
{{- end }}

{{/*
Number of the Workload Identity pool's project. Another pool project needs both
its ID and its number, so the two never come from different projects.
*/}}
{{- define "external-secrets-gcp-infra.poolProjectNumber" -}}
{{- $pool := .Values.workloadIdentityPool }}
{{- if and $pool.projectId (not $pool.projectNumber) (ne $pool.projectId .Values.projectId) }}
{{- fail "workloadIdentityPool.projectNumber is required with workloadIdentityPool.projectId" }}
{{- end }}
{{- $number := required "projectNumber is required when mode is direct" (default .Values.projectNumber $pool.projectNumber) }}
{{- /* An unquoted number in a values file is a float, which would print as 1.2e+11. */}}
{{- int64 $number }}
{{- end }}

{{/*
The IAM principal identifier that mode direct grants access to
*/}}
{{- define "external-secrets-gcp-infra.principal" -}}
{{- $type := .Values.principal.type }}
{{- $poolProject := include "external-secrets-gcp-infra.poolProjectId" . }}
{{- $pool := printf "iam.googleapis.com/projects/%s/locations/global/workloadIdentityPools/%s.svc.id.goog" (include "external-secrets-gcp-infra.poolProjectNumber" .) $poolProject }}
{{- if eq $type "serviceAccount" }}
{{- printf "principal://%s/subject/ns/%s/sa/%s" $pool .Values.kubernetesServiceAccount.namespace .Values.kubernetesServiceAccount.name }}
{{- else if eq $type "serviceAccountUid" }}
{{- printf "principal://%s/kubernetes.serviceaccount.uid/%s" $pool (required "principal.serviceAccountUid is required with principal.type serviceAccountUid" .Values.principal.serviceAccountUid) }}
{{- else if eq $type "namespace" }}
{{- printf "principalSet://%s/namespace/%s" $pool .Values.kubernetesServiceAccount.namespace }}
{{- else if eq $type "cluster" }}
{{- $cluster := .Values.principal.cluster }}
{{- if not (and $cluster.location $cluster.name) }}
{{- fail "principal.cluster.location and principal.cluster.name are required with principal.type cluster" }}
{{- end }}
{{- printf "principalSet://%s/kubernetes.cluster/https://container.googleapis.com/v1/projects/%s/locations/%s/clusters/%s" $pool $poolProject $cluster.location $cluster.name }}
{{- else }}
{{- fail (printf "principal.type must be serviceAccount, serviceAccountUid, namespace or cluster, not %q" $type) }}
{{- end }}
{{- end }}

{{- define "external-secrets-gcp-infra.googleServiceAccountEmail" -}}
{{- printf "%s@%s.iam.gserviceaccount.com" .Values.googleServiceAccount.id (include "external-secrets-gcp-infra.projectId" .) }}
{{- end }}

{{/*
An IAMPolicyMember. Config Connector does not allow changes to its role,
member or resourceRef, so the name carries a hash of them: an upgrade that
changes one creates a new object and removes the old one.
Takes a dict with root, role, member or serviceAccountRef, resourceRef and
hash (the target and member that make up the name).
*/}}
{{- define "external-secrets-gcp-infra.policyMember" -}}
{{- $root := .root }}
apiVersion: iam.cnrm.cloud.google.com/v1beta1
kind: IAMPolicyMember
metadata:
  name: {{ include "external-secrets-gcp-infra.fullname" $root | trunc 54 | trimSuffix "-" }}-{{ printf "%s|%s" .role .hash | sha256sum | trunc 8 }}
  namespace: {{ include "external-secrets-gcp-infra.namespace" $root }}
  labels:
    {{- include "external-secrets-gcp-infra.labels" $root | nindent 4 }}
  {{- include "external-secrets-gcp-infra.annotations" $root | nindent 2 }}
spec:
  {{- if .serviceAccountRef }}
  memberFrom:
    serviceAccountRef:
      name: {{ .serviceAccountRef }}
  {{- else }}
  member: {{ .member }}
  {{- end }}
  role: {{ .role }}
  resourceRef:
    {{- toYaml .resourceRef | nindent 4 }}
{{- end }}
