# Ghost on Kubernetes

**English** | [Español](README.es.md)

Deploy Ghost v6 on Kubernetes with hardened, multi-arch container images and ready-to-use Helm and Kustomize deployments.

Maintained by [SREDevOps.org](https://www.sredevops.org).

[![Build Multiarch](https://github.com/sredevopsorg/ghost-on-kubernetes/actions/workflows/multi-build.yaml/badge.svg?branch=main)](https://github.com/sredevopsorg/ghost-on-kubernetes/actions/workflows/multi-build.yaml) [![Image Size](https://ghcr-badge.egpl.dev/sredevopsorg/ghost-on-kubernetes/size?color=%2344cc11&tag=main&label=main+image+size)](https://github.com/sredevopsorg/ghost-on-kubernetes/pkgs/container/ghost-on-kubernetes) [![OpenSSF Scorecard](https://api.securityscorecards.dev/projects/github.com/sredevopsorg/ghost-on-kubernetes/badge)](https://securityscorecards.dev/viewer/?uri=github.com/sredevopsorg/ghost-on-kubernetes) [![OpenSSF Best Practices](https://www.bestpractices.dev/projects/8888/badge)](https://www.bestpractices.dev/projects/8888) [![Artifact Hub](https://img.shields.io/endpoint?url=https://artifacthub.io/badge/repository/ghost-on-kubernetes)](https://artifacthub.io/packages/search?repo=ghost-on-kubernetes)

[Watch the project overview](https://github.com/user-attachments/assets/d14c4881-f587-4687-af0b-e925e58d12b7)

## Deploy

### Helm (recommended)

Install the chart from our Helm repository. Replace the domain and storage class with your own values:

```bash
helm repo add sredevopsorg https://sredevopsorg.github.io/ghost-on-kubernetes
helm repo update
helm install my-ghost sredevopsorg/ghost-on-kubernetes \
  --namespace ghost --create-namespace \
  --set ghost.url=https://yourdomain.tld \
  --set ingress.hosts[0].host=yourdomain.tld \
  --set ingress.tls.hosts[0]=yourdomain.tld \
  --set persistence.ghost.storageClassName=your-storage-class \
  --set persistence.mysql.storageClassName=your-storage-class
```

The [chart README](Charts/ghost-on-kubernetes/README.md) covers all values, TLS, high availability, upgrades, and troubleshooting. The [chart examples](Charts/ghost-on-kubernetes/examples) include ready-made values files for production, HA, external MySQL, and manual TLS.

### Kustomize or plain manifests

Clone the repository, review the placeholders, and apply a Kustomize overlay:

```bash
git clone https://github.com/sredevopsorg/ghost-on-kubernetes.git
cd ghost-on-kubernetes
kubectl kustomize deploy/overlays/production   # review the rendered resources
kubectl apply -k deploy/overlays/production    # apply them
```

The base manifests live in [deploy/base](deploy/base), with example overlays in [deploy/overlays](deploy/overlays) and reusable components in [deploy/components](deploy/components). You can also apply the base with `kubectl apply -k deploy/` or apply the files individually. See the [deployment guide](deploy/README.md) for the overlay and component catalog, direct-apply order, and local preview instructions.

## Images and security

All image variants are published under `ghcr.io/sredevopsorg/ghost-on-kubernetes`. The development and Docker-compatible variants add a suffix to every tag.

| Dockerfile | Tag suffix | Use for |
| :--------- | :--------- | :------ |
| [Dockerfile](Dockerfile) | none | Production image for Kubernetes |
| [Dockerfile-dev.dockerfile](Dockerfile-dev.dockerfile) | `-dev` | Development mode with SQLite support, for local testing |
| [Dockerfile-docker.dockerfile](Dockerfile-docker.dockerfile) | `-docker` | Production mode with SQLite support, Docker Hub paths (`/var/lib/ghost`), and use outside Kubernetes |

The images are built on Node 26 and run on Google Distroless Debian 13 (Node.js 26). Ghost is installed from the official release tarball, pinned by version and SHA-256, with dependencies from Ghost's pruned lockfile. Node 26 no longer ships Corepack, so the build installs a pinned version of it. Build-time dependencies do not reach the final image.

Security defaults:

* Ghost and MySQL containers run as the non-root UID 65532 in the provided Kubernetes deployments.
* The Distroless Ghost runtime contains no shell or package manager.
* The base manifests use init containers to set volume ownership; the Helm chart uses `fsGroup` and offers its init containers as an opt-in for storage drivers that do not apply it.
* Images are built for `amd64` and `arm64`.

The `-docker` image runs as UID/GID 65532 instead of the Docker Hub image's UID/GID 1000. To reuse data created by the official image, run this image with `--user 1000:1000` or update the file ownership. See [SECURITY.md](SECURITY.md) for vulnerability reporting.

## Configuration and guides

| Need | Read |
| :--- | :--- |
| Helm values, TLS, HA, upgrades | [Helm chart README](Charts/ghost-on-kubernetes/README.md) |
| Kustomize, overlays, direct manifest apply, local preview | [Deployment guide](deploy/README.md) |
| Valkey/Redis caching and external cache endpoints | [Valkey setup guide](docs/VALKEY_SETUP.md) |
| Sample Ghost configuration Secrets | [examples/](examples) |
| All documentation | [Documentation index](docs/README.md) |
| Contributing | [CONTRIBUTING.md](CONTRIBUTING.md) |

For Ghost settings not modelled by the chart or manifests, see the [official Ghost configuration documentation](https://ghost.org/docs/config/#custom-configuration-files).

## License and credits

* This project is licensed under the MIT License. See [LICENSE](LICENSE).
* Ghost CMS is licensed under the [MIT License](https://github.com/TryGhost/Ghost/blob/main/LICENSE).
* Node.js and Distroless images are licensed by their respective owners.

## Star history

![Star History Chart](https://api.star-history.com/svg?repos=sredevopsorg/ghost-on-kubernetes&type=Date&theme=dark)
