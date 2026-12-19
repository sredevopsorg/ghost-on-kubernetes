# Deploying Ghost on Kubernetes with Kustomize

The manifests in this directory are consumed with [Kustomize](https://kustomize.io/):

```
deploy/
├── kustomization.yaml          # default entry point -> base (kubectl apply -k deploy/)
├── base/                       # the plain manifests, one base for every overlay
│   ├── kustomization.yaml
│   └── 00-namespace.yaml ... 07-ingress.yaml
├── components/                 # reusable, opt-in building blocks
│   ├── external-mysql/
│   ├── external-valkey/
│   ├── ingress-nginx/
│   ├── ingress-cert-manager/
│   └── ha/
└── overlays/                   # environment / scenario variations
    ├── development/
    ├── production/
    └── external-services/
```

If you prefer a fully parameterized install, use the [Helm chart](../Charts/ghost-on-kubernetes/README.md)
instead. Kustomize has no templating: overlays are plain patches.

## Prerequisites

* `kustomize` v5 or newer, or `kubectl` v1.24+ (which embeds Kustomize).
* A StorageClass, unless you set one explicitly (see below).

## Quick start

```bash
# Render an overlay without applying it
kubectl kustomize deploy/overlays/development

# Apply the base or an example overlay
kubectl apply -k deploy/
kubectl apply -k deploy/overlays/production
```

Every overlay is an example: review its domain, storage class, and credentials
before applying it. For a local test deployment, see [Preview locally](#preview-locally).

## The base

`deploy/base/` contains the base manifests:

| File | Objects |
| :---- | :---- |
| 00-namespace.yaml | Namespace `ghost-on-kubernetes` |
| 01-mysql-config.yaml, 01-tls.yaml, 01-valkey-config.yaml, 04-ghost-config.yaml | Secrets |
| 02-pvc.yaml | 3 PersistentVolumeClaims |
| 03-service.yaml | 3 Services |
| 05-mysql.yaml | StatefulSet `ghost-on-kubernetes-mysql` |
| 05-valkey.yaml | Deployment `ghost-on-kubernetes-valkey` |
| 06-ghost-deployment.yaml | Deployment `ghost-on-kubernetes` |
| 07-ingress.yaml | Ingress `ghost-on-kubernetes-ingress` |

Every object sets `metadata.namespace: ghost-on-kubernetes`. Editing the base is
the simplest way to change values for a single deployment.

### Apply the manifests without Kustomize

You can apply the files one by one from the repository root. Use this order so
the namespace, configuration, and storage exist before the workloads that use
them:

```bash
kubectl apply -f deploy/base/00-namespace.yaml
kubectl apply -f deploy/base/01-mysql-config.yaml
kubectl apply -f deploy/base/01-valkey-config.yaml
kubectl apply -f deploy/base/04-ghost-config.yaml
kubectl apply -f deploy/base/01-tls.yaml
kubectl apply -f deploy/base/02-pvc.yaml
kubectl apply -f deploy/base/03-service.yaml
kubectl apply -f deploy/base/05-mysql.yaml
kubectl apply -f deploy/base/05-valkey.yaml
kubectl apply -f deploy/base/06-ghost-deployment.yaml
kubectl apply -f deploy/base/07-ingress.yaml
```

`kubectl apply -k deploy/` applies the same objects in one operation.

## Preview locally

The development overlay sets Ghost's public and admin URLs to
`http://localhost:2368`, removes the Ingress, and drops the placeholder TLS
Secret:

```bash
kubectl apply -k deploy/overlays/development
kubectl port-forward -n ghost-on-kubernetes service/ghost-on-kubernetes-service 2368:2368
```

Open <http://localhost:2368>. For another overlay, set both `url` and
`admin.url` in Ghost's configuration to `http://localhost:2368`, update its
Secret, and restart the Ghost pods.

## Overlays

| Overlay | What it does |
| :---- | :---- |
| `overlays/development` | Removes the pinned `storageClassName` so the cluster default is used, and serves the site on `http://localhost:2368` without TLS. Single replica. |
| `overlays/production` | Sets storage class `standard` + 10Gi, larger Ghost resources, `https://blog.example.com` in both the Ingress and Ghost's config, TLS from `tls-secret`. |
| `overlays/external-services` | Removes the in-cluster MySQL and Valkey workloads (and their PVCs, Services, Secrets) and repoints Ghost at external MySQL and Valkey/Redis endpoints. |

**Every value in these overlays is a placeholder.** Review them (domain, storage
class, credentials) before applying.

## Components

Components are reusable patch bundles. Reference them from any overlay:

```yaml
apiVersion: kustomize.config.k8s.io/v1beta1
kind: Kustomization
resources:
  - ../../base
components:
  - ../../components/ingress-nginx
```

| Component | What it does |
| :---- | :---- |
| `external-mysql` | Deletes the MySQL Secret/StatefulSet/Service/PVC and points Ghost at an external MySQL server. |
| `external-valkey` | Deletes the Valkey Secret/Deployment/Service/PVC and points Ghost at an external Valkey/Redis server. |
| `ingress-nginx` | Switches the Ingress class from Traefik to NGINX. |
| `ingress-cert-manager` | Removes the placeholder TLS Secret, adds a cert-manager `Certificate` and annotates the Ingress. Requires the cert-manager CRDs. |
| `ha` | Runs 2 Ghost replicas and switches the content PVC to `ReadWriteMany`. |

**`external-mysql` and `external-valkey` cannot be combined in the same overlay.**
Each one rewrites the whole `stringData["config.production.json"]` value, so the
last patch applied would win and drop the other change. Use
`overlays/external-services` when both services are external, or copy that
overlay and edit its single config patch.

## Writing your own overlay

```bash
mkdir -p deploy/overlays/my-blog
```

`deploy/overlays/my-blog/kustomization.yaml`:

```yaml
apiVersion: kustomize.config.k8s.io/v1beta1
kind: Kustomization
resources:
  - ../../base
components:
  - ../../components/ingress-nginx
patches:
  # All PVCs: use my StorageClass and 20Gi.
  - target:
      kind: PersistentVolumeClaim
    patch: |-
      - op: replace
        path: /spec/storageClassName
        value: my-storage-class
      - op: replace
        path: /spec/resources/requests/storage
        value: 20Gi
  # One named object: the file must live inside this overlay directory.
  - path: ingress-patch.yaml
    target:
      kind: Ingress
      name: ghost-on-kubernetes-ingress
```

Then `kubectl apply -k deploy/overlays/my-blog`.

Patch files live under the overlay that uses them - the default Kustomize load
restrictor rejects patch files or manifests referenced from above the overlay
root, which is why shared logic is packaged as components instead.

## Common tasks

### Change the storage class or size

Patch every PVC with a JSON6902 patch that has no `name`, as in the example
above, or set a class on one PVC only by adding a `name`.

The base pins `storageClassName: ""`, which disables dynamic provisioning. Use
`- op: remove` to fall back to the cluster default instead.

### Change the domain, mail or database settings

Ghost reads one JSON file, `config.production.json`, stored in the
`ghost-config-prod` Secret. A single JSON value cannot be partially patched, so
an overlay has to replace the whole value. Copy
`deploy/base/04-ghost-config.yaml` into a patch file in your overlay, change the
values, and reference it:

```yaml
patches:
  - path: ghost-config-patch.yaml
    target:
      kind: Secret
      name: ghost-config-prod
```

`ghost-config-patch.yaml` looks like:

```yaml
apiVersion: v1
kind: Secret
metadata:
  name: ghost-config-prod
  namespace: ghost-on-kubernetes
type: Opaque
stringData:
  config.production.json: |-
    { ... full config ... }
```

The shipped overlays/components do exactly this; CI checks that every config
patch keeps the same top-level keys as the base secret so the copies cannot
silently drift.

### Provide real credentials

Do not commit secrets. Put them in a patch file whose name contains `.local`
(for example `secrets.local.yaml`) - `.gitignore` already excludes
`***/*.local*` - and reference it from the overlay:

```yaml
patches:
  - path: secrets.local.yaml
    target:
      kind: Secret
      name: ghost-on-kubernetes-valkey-env
```

`secretGenerator` with `behavior: merge` does **not** merge into secrets that
the base defines as resources, so use patches.

### Change the namespace

Set `namespace:` and replace the base Namespace object (Kustomize rewrites
`metadata.namespace` but does not rename the Namespace itself):

`deploy/overlays/my-ghost/kustomization.yaml`:

```yaml
apiVersion: kustomize.config.k8s.io/v1beta1
kind: Kustomization
namespace: my-ghost
resources:
  - ../../base
  - namespace.yaml
patches:
  - target:
      kind: Namespace
      name: ghost-on-kubernetes
    patch: |-
      $patch: delete
      apiVersion: v1
      kind: Namespace
      metadata:
        name: ghost-on-kubernetes
```

`namespace.yaml` is a plain Namespace named `my-ghost`. Ghost talks to MySQL and
Valkey through short in-namespace service names, so no other reference needs to
change.

### Enable high availability

```yaml
components:
  - ../../components/ha
patches:
  - target:
      kind: PersistentVolumeClaim
    patch: |-
      - op: replace
        path: /spec/storageClassName
        value: my-rwx-storage-class
```

`k8s-ghost-content` must be `ReadWriteMany`; Ghost itself does not officially
support clustering (see the note in `base/02-pvc.yaml`).

## Conventions and limitations

* **Patch files must carry `metadata.namespace`** when they are not attached to a
  `target:` selector; the base sets the namespace explicitly and a namespace-less
  patch will fail with `no resource matches strategic merge patch`.
* **Do not use `namePrefix` or `nameSuffix`.** Ghost's `config.production.json`,
  the Ingress backend, the volume and the secret references contain literal
  object names that Kustomize cannot rewrite.
* **Prefer `target:` selectors.** A JSON6902 patch whose target has no `name`
  applies to every match: handy for the three PVCs, wrong for `kind: Deployment`
  (Ghost and Valkey).
* **Config patches replace the whole JSON** - see above.
* **cert-manager resources** are not part of the Kubernetes core schemas; validate
  them with `kubeconform -ignore-missing-schemas`.

## Validating changes

```bash
for t in deploy deploy/base deploy/overlays/*; do kustomize build "$t" >/dev/null || echo "FAILED $t"; done
kustomize build deploy/base | kubeconform -strict -ignore-missing-schemas -summary -
```

The `Kustomize Validation` workflow runs the same checks on pull requests that
touch `deploy/**`.
