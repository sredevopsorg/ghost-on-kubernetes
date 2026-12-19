# Documentation

Start with the [root README](../README.md) for an overview of the project, the container images, and the available deployment paths.

## Guides

| Task | Guide |
| :--- | :--- |
| Install with Helm | [Helm chart README](../Charts/ghost-on-kubernetes/README.md) |
| Deploy with Kustomize or plain manifests | [Deployment guide](../deploy/README.md) |
| Configure Valkey/Redis caching | [Valkey setup guide](VALKEY_SETUP.md) |
| Use an example Ghost configuration | [examples/](../examples) |

Each deployment guide is the source of truth for its own installation method. The Helm chart's values, TLS, high-availability, upgrade, and troubleshooting instructions live with the chart; the manifest, overlay, and component instructions live next to the manifests.

## Project information

* [Image variants and security defaults](../README.md#images-and-security)
* [Security policy](../SECURITY.md)
* [Contributing](../CONTRIBUTING.md)
* [License](../LICENSE)
