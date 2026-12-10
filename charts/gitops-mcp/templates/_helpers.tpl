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

{{/*
Rendered policy.yaml content. policy.repositoryDefaults is not part of the
server's strict policy schema: its keys are shallow-merged into every
policy.repositories entry (entry keys win, including false/empty values) and
then dropped. When secrets.gitCA is enabled, caBundleFile defaults to the
mounted CA bundle. Required overlay keys are checked after merging.
*/}}
{{- define "gitops-mcp.policy" -}}
{{- $policy := omit .Values.policy "repositoryDefaults" -}}
{{- $defaults := deepCopy (.Values.policy.repositoryDefaults | default dict) -}}
{{- if and .Values.secrets.gitCA .Values.secrets.gitCA.enabled (not (hasKey $defaults "caBundleFile")) -}}
{{- $_ := set $defaults "caBundleFile" (printf "/etc/gitops-mcp/ca/%s" (.Values.secrets.gitCA.key | default "ca.crt")) -}}
{{- end -}}
{{- $repos := dict -}}
{{- range $id, $repo := .Values.policy.repositories -}}
{{- $merged := deepCopy $defaults -}}
{{- range $k, $v := $repo -}}
{{- $_ := set $merged $k $v -}}
{{- end -}}
{{- range $req := list "forge" "repoURL" "allowedPaths" "editProfile" -}}
{{- if not (hasKey $merged $req) -}}
{{- fail (printf "policy.repositories.%s.%s is required (set it on the entry or in policy.repositoryDefaults)" $id $req) -}}
{{- end -}}
{{- end -}}
{{- $_ := set $repos $id $merged -}}
{{- end -}}
{{- $_ := set $policy "repositories" $repos -}}
{{- toYaml $policy -}}
{{- end }}
