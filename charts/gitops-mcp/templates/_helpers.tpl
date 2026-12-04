{{/*
Chart name (used in labels).
*/}}
{{- define "gitops-mcp.name" -}}
{{- default "openstack-gitops-mcp" .Values.nameOverride | trunc 63 | trimSuffix "-" -}}
{{- end }}

{{/*
Fully qualified resource name.
Defaults to "openstack-gitops-mcp" so the Service DNS name matches
https://openstack-gitops-mcp.<namespace>.svc:8443/mcp.
*/}}
{{- define "gitops-mcp.fullname" -}}
{{- if .Values.fullnameOverride -}}
{{- .Values.fullnameOverride | trunc 63 | trimSuffix "-" -}}
{{- else -}}
{{- include "gitops-mcp.name" . -}}
{{- end -}}
{{- end }}

{{/*
Chart name and version for the helm.sh/chart label.
*/}}
{{- define "gitops-mcp.chart" -}}
{{- printf "%s-%s" .Chart.Name .Chart.Version | replace "+" "_" | trunc 63 | trimSuffix "-" -}}
{{- end }}

{{/*
Common labels.
*/}}
{{- define "gitops-mcp.labels" -}}
helm.sh/chart: {{ include "gitops-mcp.chart" . }}
{{ include "gitops-mcp.selectorLabels" . }}
app.kubernetes.io/part-of: rhoso-gitops
app.kubernetes.io/managed-by: {{ .Release.Service }}
{{- end }}

{{/*
Selector labels.
*/}}
{{- define "gitops-mcp.selectorLabels" -}}
app.kubernetes.io/name: {{ include "gitops-mcp.name" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
{{- end }}

{{/*
Container image reference. Prefers digest pinning over tag when image.digest is set.
*/}}
{{- define "gitops-mcp.image" -}}
{{- if .Values.image.digest -}}
{{- printf "%s@%s" .Values.image.repository .Values.image.digest -}}
{{- else -}}
{{- printf "%s:%s" .Values.image.repository (default .Chart.AppVersion .Values.image.tag) -}}
{{- end -}}
{{- end }}

{{/*
Secret name helpers.
*/}}
{{- define "gitops-mcp.tlsSecretName" -}}
{{- default (printf "%s-tls" (include "gitops-mcp.fullname" .)) .Values.tls.secretName -}}
{{- end }}

{{- define "gitops-mcp.mtlsClientCASecretName" -}}
{{- default (printf "%s-client-ca" (include "gitops-mcp.fullname" .)) .Values.mtls.clientCASecretName -}}
{{- end }}

{{- define "gitops-mcp.signingKeySecretName" -}}
{{- default (printf "%s-signing-key" (include "gitops-mcp.fullname" .)) .Values.secrets.signingKey.secretName -}}
{{- end }}

{{- define "gitops-mcp.credentialsSecretName" -}}
{{- default (printf "%s-credentials" (include "gitops-mcp.fullname" .)) .Values.secrets.credentials.secretName -}}
{{- end }}

{{- define "gitops-mcp.knownHostsSecretName" -}}
{{- default (printf "%s-known-hosts" (include "gitops-mcp.fullname" .)) .Values.secrets.knownHosts.secretName -}}
{{- end }}

{{- define "gitops-mcp.gitCASecretName" -}}
{{- default (printf "%s-git-ca" (include "gitops-mcp.fullname" .)) .Values.secrets.gitCA.secretName -}}
{{- end }}
