# gitops-mcp Helm chart

This chart deploys and operates the hardened `openstack-gitops-mcp` server in
a dedicated GitOps namespace (default: `rhoso-gitops`). Forge write
credentials, commit signing keys, and the administrator-owned `policy.yaml`
live strictly inside that namespace—never in the `openstack` namespace
where `OpenStackAssistant` runs.

## Cross-system contract with `OpenStackAssistant`

The chart values are the authoritative source for the four values shared with
the `OpenStackAssistant` CR in the `openstack` namespace:

| Contract item | Chart value | Default | `OpenStackAssistant` CR field |
| --- | --- | --- | --- |
| Endpoint URL | `https://openstack-gitops-mcp.<release-ns>.svc:<port>/mcp` | `https://openstack-gitops-mcp.rhoso-gitops.svc:8443/mcp` | `spec.mcpServers[].url` |
| Audience | `policy.auth.tokenReviewAudience` | `openstack-gitops-mcp.rhoso-gitops` | `spec.mcpServers[].audience` |
| Allowed SA subject | `policy.auth.allowedServiceAccounts` | `system:serviceaccount:openstack:openstackassistant-upgrade` | derived from CR name (`openstackassistant-<name>`) |
| Serving CA secret | `caReplication.targetSecretName` (key `ca.crt`) | `gitops-mcp-ca` (in `openstack` ns) | `spec.mcpServers[].caBundleSecretName` |

Example `OpenStackAssistant` CR snippet matching the chart defaults:

```yaml
apiVersion: assistant.openstack.org/v1beta1
kind: OpenStackAssistant
metadata:
  name: upgrade
  namespace: openstack
spec:
  mcpServers:
    - name: gitops
      url: https://openstack-gitops-mcp.rhoso-gitops.svc:8443/mcp
      audience: openstack-gitops-mcp.rhoso-gitops
      caBundleSecretName: gitops-mcp-ca
```

## Key configuration values

| Key | Description | Default |
| --- | --- | --- |
| `replicas` | Server replica count (`0` acts as an admin kill-switch for all AI proposals without affecting the RHOSO control plane). | `1` |
| `image.repository` | Container image repository. | `quay.io/openstack-k8s-operators/gitops-mcp` |
| `image.digest` | SHA-256 digest (takes precedence over `image.tag`; recommended for production). | `""` |
| `image.tag` | Container image tag (used when `image.digest` is empty). | `latest` |
| `port` | HTTPS listening port and ClusterIP Service port. | `8443` |
| `policy` | Full `policy.yaml` object (`repositories`, `auth`, `limits`) rendered into `openstack-gitops-mcp-policy` ConfigMap and parsed strictly by the server (unknown fields fail closed). | no overlays; `auth`/`limits` defaults |
| `policy.repositories` | **Required.** GitOps overlay repositories keyed by overlay id (`[A-Za-z0-9_-]+`). Each overlay sets its forge/repo settings, `allowedPaths` (checkout read scope), `editProfile` (Semantic Diff Gate write scope), and optional `argoApp` hint. See [Policy overlays](#policy-overlays). | `{}` (must be set) |
| `policy.repositoryDefaults` | Keys shallow-merged into every `policy.repositories` entry (entry keys win); not rendered into `policy.yaml`. See [Shared repository defaults](#shared-repository-defaults). | `{}` |
| `credentials.forgeTokenFile` | Server-wide forge token file (`--forge-token-file`). Leave empty when each repository sets its own `forgeTokenFile`; presets set `/etc/gitops-mcp/credentials/forge-token` where a single token is used. | `""` |
| `tls.selfSignedCA.enabled` | Bootstrap a namespace-scoped self-signed CA `Issuer` for serving TLS certs. | `true` |
| `tls.issuerRef` | External cert-manager `Issuer`/`ClusterIssuer` (used when `tls.issuerRef.name` is set or `tls.selfSignedCA.enabled: false`). | `{kind: ClusterIssuer}` |
| `mtls.enabled` | Enable mutual TLS client certificate verification (`--tls-client-ca`) alongside TokenReview auth. | `false` |
| `networkPolicy.enabled` | Restrict ingress on `:8443` exclusively to assistant pods in `networkPolicy.fromNamespace`. | `true` |
| `networkPolicy.fromNamespace` | Namespace allowed to reach the MCP server. | `openstack` |
| `networkPolicy.assistantPodLabels` | Pod selector labels for `OpenStackAssistant` pods. | `{service: openstackassistant}` |
| `secrets.backend` | Secret sync mechanism: `eso` (`ExternalSecret`), `vso` (`VaultStaticSecret`), or `none` (out-of-band / `values-secret.yaml`). | `eso` |
| `caReplication.enabled` | Replicate serving CA (`ca.crt`) into `caReplication.targetNamespace` as `caReplication.targetSecretName`. | `true` |
| `caReplication.mode` | `eso` (ESO Kubernetes provider), `eso-store` (existing SecretStore/Vault), or `trust-manager` (`trust.cert-manager.io/v1alpha1` Bundle). | `eso` |

## Forge presets

Ready-to-use values presets for all supported Git forges live under `presets/`:

- `presets/values-github.yaml`
- `presets/values-gitlab.yaml`
- `presets/values-forgejo.yaml`
- `presets/values-gerrit.yaml`
- `presets/values-bitbucket.yaml`
- `presets/values-standalone-tworepo.yaml`

Each preset defines a single example `prod-controlplane` overlay. Because Helm
deep-merges maps, overlays from a preset are merged with overlays from your own
values file; set an overlay id to `null` to drop it.

Pass the desired preset alongside your environment-specific values file (or
reference it from an Argo CD `Application` pointing to `charts/gitops-mcp`):

```bash
helm install gitops-mcp charts/gitops-mcp \
  --namespace rhoso-gitops --create-namespace \
  -f charts/gitops-mcp/presets/values-gitlab.yaml \
  -f my-values.yaml
```

## Policy overlays

`policy.repositories` configures one or more GitOps overlays the assistant can
check out (read-only snapshots pinned to the actively-deployed revision) and
propose signed patches against. The chart ships **no** default overlays, so
rendering fails schema validation until at least one is configured:

```yaml
policy:
  repositories:
    prod-controlplane:
      forge: gitlab                 # github | gitlab | forgejo | bitbucket | gerrit | standalone
      repoURL: https://gitlab.example.com/rhoso/gitops-prod.git
      apiURL: https://gitlab.example.com/api/v4
      owner: rhoso
      name: gitops-prod
      baseBranch: main
      branchPrefix: ai-proposed/
      requireSignedCommits: true
      argoApp: rhoso-prod-ctlplane-version   # optional Argo CD Application hint
      description: >-                        # optional guidance shown by gitops_list_overlays
        Prod control plane version. Bump OpenStackVersion here for minor updates.
      allowedPaths:                          # read scope (checkout snapshot)
        - clusters/prod/controlplane/**
      editProfile:                           # write scope (Semantic Diff Gate)
        allowedPaths:
          - clusters/prod/controlplane/version/*.yaml
        allowedGVKs:
          - core.openstack.org/v1beta1/OpenStackVersion
        allowedFieldPaths:
          - /spec/targetVersion
          - /metadata/annotations/*
        deniedFieldPaths:
          - /metadata/annotations/argocd.argoproj.io~1sync-options
        allowFileCreation: false
        allowFileDeletion: false
        maxFiles: 2
```

`gitops_list_overlays` returns each overlay's `description` and `editProfile`,
so the agent can see what it may change before drafting a patch.

`description` needs a gitops-mcp image that supports it. The server parses
`policy.yaml` strictly, so older images reject it.

### Shared repository defaults

When several overlays share forge settings, put them in
`policy.repositoryDefaults`. Its keys are merged into each entry before
`policy.yaml` is rendered; an entry's own keys win (including `false`), and
nested maps such as `editProfile` are replaced as a whole. `forge`, `repoURL`,
`allowedPaths` and `editProfile` must be present after merging, or rendering
fails.

```yaml
policy:
  repositoryDefaults:
    forge: gitlab
    apiURL: https://gitlab.example.com/api/v4
    owner: rhoso
    baseBranch: main
    branchPrefix: ai-proposed/
    requireSignedCommits: true
    authorName: openstack-gitops-mcp
    authorEmail: gitops-mcp@example.com
  repositories:
    prod-controlplane:
      repoURL: https://gitlab.example.com/rhoso/gitops-prod.git
      name: gitops-prod
      forgeTokenFile: /etc/gitops-mcp/credentials/gitops-prod-token
      allowedPaths: [...]
      editProfile: {...}
```

When `secrets.gitCA.enabled` is `true`, `caBundleFile` defaults to the mounted
bundle (`/etc/gitops-mcp/ca/<secrets.gitCA.key>`) unless set in the defaults
or on an entry.

Paths and globs must be repo-relative, must not contain `..`, and must not
target governance areas (`.git`, `.github`, `.gitlab-ci.yml`, `CODEOWNERS`,
`argocd`, `policies`); the server enforces the full rule set at startup.

## Secrets

All secrets are stored in the release namespace (for example `rhoso-gitops`, never `openstack`):

- `openstack-gitops-mcp-signing-key` — Ed25519 SSH signing key (`id_ed25519`)
- `openstack-gitops-mcp-credentials` — forge/Git credentials (`forge-token`, `git-token`, `ssh-privatekey`, or `github-app.pem`)
- `openstack-gitops-mcp-known-hosts` (optional, `secrets.knownHosts.enabled: true`) — pinned SSH `known_hosts`
- `openstack-gitops-mcp-git-ca` (optional, `secrets.gitCA.enabled: true`) — custom HTTPS CA bundle (`ca.crt`)

When using `secrets.backend: none`, create these Secrets out-of-band in the
release namespace before starting the server.

## CA replication into `openstack`

By default (`caReplication.mode: eso`), the chart creates a least-privilege
`ServiceAccount` (`gitops-mcp-ca-reader`), a namespaced `Role`/`RoleBinding`
scoped exclusively to `get` on the serving TLS Secret in `rhoso-gitops`, an ESO
Kubernetes-provider `SecretStore`, and an `ExternalSecret` in `openstack` that
materializes the `gitops-mcp-ca` Secret containing only `ca.crt`.

Alternative modes:
- `caReplication.mode: eso-store` — read `ca.crt` from an existing ESO
  `SecretStore` / `ClusterSecretStore` (e.g., `vault-backend`).
- `caReplication.mode: trust-manager` — render a cert-manager `trust-manager`
  `Bundle` targeting the `openstack` namespace.

## Validation

```bash
helm lint charts/gitops-mcp -f charts/gitops-mcp/values.yaml -f charts/gitops-mcp/ci/test-values.yaml
helm unittest charts/gitops-mcp
helm template gitops-mcp charts/gitops-mcp --namespace rhoso-gitops -f charts/gitops-mcp/ci/test-values.yaml
```
