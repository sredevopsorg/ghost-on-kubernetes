# Valkey/Redis cache setup

Ghost can cache public posts, tags, images, redirects, and statistics in Valkey or Redis. This guide covers the base manifests and Kustomize overlays, which deploy Valkey and enable caching by default. For the Helm chart, set the `valkey.*` values described in the [chart README](../Charts/ghost-on-kubernetes/README.md); the bundled Valkey is disabled by default there.

Valkey is a cache, not a database. If it is unavailable, Ghost still reads content from MySQL, but requests that depend on the cache are slower.

## What the base configures

The base manifests wire Valkey and Ghost together with authentication enabled:

| File | Role |
| :--- | :--- |
| `deploy/base/01-valkey-config.yaml` | Stores `VALKEY_PASSWORD` in the `ghost-on-kubernetes-valkey-env` Secret. |
| `deploy/base/05-valkey.yaml` | Starts Valkey with `--requirepass` and reads the password from that Secret. |
| `deploy/base/03-service.yaml` | Exposes Valkey internally on port 6379. |
| `deploy/base/02-pvc.yaml` | Provides `ghost-on-kubernetes-valkey-pvc` for Valkey data. |
| `deploy/base/04-ghost-config.yaml` | Configures Ghost's cache adapters to connect to `ghost-on-kubernetes-valkey-service`. |
| `deploy/base/06-ghost-deployment.yaml` | Passes `VALKEY_PASSWORD` to the Ghost container. |

The placeholder password is `changeme`. Before deploying to production, set the same strong password in both `01-valkey-config.yaml` and the `Redis.password` field in `04-ghost-config.yaml`. If you change it later, update both files and restart the Valkey and Ghost pods.

If you use overlays or patches, set the password in patches rather than editing the base. The [deployment guide](../deploy/README.md) shows how to patch Secrets and the Ghost configuration.

## Deploy

Apply the base or an overlay from the repository root:

```bash
kubectl apply -k deploy/
# or
kubectl apply -k deploy/overlays/production
```

See the [deployment guide](../deploy/README.md) for the direct file apply order and overlay details.

## Cache settings

The cache configuration lives in `deploy/base/04-ghost-config.yaml` under `adapters.cache`. The base enables the `Redis` adapter and these TTLs, in seconds:

| Adapter | TTL | Duration |
| :------ | --: | :------- |
| `imageSizes` | 86400 | 1 day |
| `gscan` | 43200 | 12 hours |
| `postsPublic` | 1800 | 30 minutes |
| `tagsPublic` | 3600 | 1 hour |
| `linkRedirectsPublic` | 7200 | 2 hours |
| `stats` | 900 | 15 minutes |

Adjust these values if you need a different cache lifetime. Keep the `host`, `port`, `username`, and `password` aligned with the Valkey deployment or the external service.

## Use an external Valkey or Redis

Add the `external-valkey` component to an overlay:

```yaml
components:
  - ../../components/external-valkey
```

The component removes the in-cluster Valkey Secret, Deployment, Service, and PVC, then points Ghost's configuration at an external server. Update the placeholder host, port, and credentials in the component's `ghost-config-patch.yaml` (or in your own overlay patch).

Do not combine `external-valkey` and `external-mysql` in the same overlay: both replace the entire Ghost configuration value, so the last one wins. Use the `overlays/external-services` overlay, or copy it if you need both external services.

## Example configurations

The caching examples are complete Secret manifests:

* `examples/config.production-caching.sample.yaml`
* `examples/config.development-caching.sample.yaml`

Use them as starting points for a Ghost configuration with caching. When using Kustomize, prefer editing the relevant configuration patch so the rest of the base stays intact.

## Storage and resources

The base Valkey PVC requests 1Gi with `ReadWriteOnce` access in `deploy/base/02-pvc.yaml`. The Valkey Deployment requests 128Mi memory and 100m CPU, with limits of 512Mi and 500m in `deploy/base/05-valkey.yaml`. Adjust these through your overlay patches when you need more storage or capacity.

## Troubleshooting

The Ghost image is Distroless and has no shell. Use `kubectl logs`, `kubectl describe`, and Secret inspection from your local machine instead of opening a shell in the Ghost container.

### Valkey pod does not start

Check its logs and events:

```bash
kubectl logs -n ghost-on-kubernetes deployment/ghost-on-kubernetes-valkey --tail=100
kubectl describe pod -n ghost-on-kubernetes -l app=ghost-on-kubernetes-valkey
kubectl get pvc -n ghost-on-kubernetes
```

### Ghost cannot connect

Check that the Service has endpoints and inspect the Ghost logs:

```bash
kubectl get endpoints -n ghost-on-kubernetes ghost-on-kubernetes-valkey-service
kubectl logs -n ghost-on-kubernetes deployment/ghost-on-kubernetes --tail=100
```

Compare the password in the Secret with the password in Ghost's configuration:

```bash
kubectl get secret ghost-on-kubernetes-valkey-env -n ghost-on-kubernetes \
  -o jsonpath='{.data.VALKEY_PASSWORD}' | base64 -d; echo
kubectl get secret ghost-config-prod -n ghost-on-kubernetes \
  -o jsonpath='{.data.config\.production\.json}' | base64 -d; echo
```

Both values must match. After changing either one, restart the Valkey and Ghost pods.

### Inspect cache data

Run `valkey-cli` inside the Valkey container, which does include a shell:

```bash
kubectl exec -n ghost-on-kubernetes deployment/ghost-on-kubernetes-valkey -- \
  sh -c 'valkey-cli -a "$VALKEY_PASSWORD" INFO stats'
kubectl exec -n ghost-on-kubernetes deployment/ghost-on-kubernetes-valkey -- \
  sh -c 'valkey-cli -a "$VALKEY_PASSWORD" --scan --pattern "ghost:*" | head'
```

## Related guides

* [Deployment guide](../deploy/README.md)
* [Helm chart README](../Charts/ghost-on-kubernetes/README.md)
* [Example Ghost configurations](../examples)
