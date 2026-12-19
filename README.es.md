# Ghost en Kubernetes

[English](README.md) | **Español**

Despliega Ghost v6 en Kubernetes con imágenes de contenedor endurecidas y multiarquitectura, y despliegues listos para usar con Helm y Kustomize.

Mantenido por [SREDevOps.org](https://www.sredevops.org).

[![Build Multiarch](https://github.com/sredevopsorg/ghost-on-kubernetes/actions/workflows/multi-build.yaml/badge.svg?branch=main)](https://github.com/sredevopsorg/ghost-on-kubernetes/actions/workflows/multi-build.yaml) [![Image Size](https://ghcr-badge.egpl.dev/sredevopsorg/ghost-on-kubernetes/size?color=%2344cc11&tag=main&label=main+image+size)](https://github.com/sredevopsorg/ghost-on-kubernetes/pkgs/container/ghost-on-kubernetes) [![OpenSSF Scorecard](https://api.securityscorecards.dev/projects/github.com/sredevopsorg/ghost-on-kubernetes/badge)](https://securityscorecards.dev/viewer/?uri=github.com/sredevopsorg/ghost-on-kubernetes) [![OpenSSF Best Practices](https://www.bestpractices.dev/projects/8888/badge)](https://www.bestpractices.dev/projects/8888) [![Artifact Hub](https://img.shields.io/endpoint?url=https://artifacthub.io/badge/repository/ghost-on-kubernetes)](https://artifacthub.io/packages/search?repo=ghost-on-kubernetes)

[Mira la presentación del proyecto](https://github.com/user-attachments/assets/d14c4881-f587-4687-af0b-e925e58d12b7)

## Desplegar

### Helm (recomendado)

Instala el chart desde nuestro repositorio de Helm. Reemplaza el dominio y la clase de almacenamiento por tus propios valores:

```bash
helm repo add sredevopsorg https://sredevopsorg.github.io/ghost-on-kubernetes
helm repo update
helm install my-ghost sredevopsorg/ghost-on-kubernetes \
  --namespace ghost --create-namespace \
  --set ghost.url=https://tudominio.tld \
  --set ingress.hosts[0].host=tudominio.tld \
  --set ingress.tls.hosts[0]=tudominio.tld \
  --set persistence.ghost.storageClassName=tu-clase-de-almacenamiento \
  --set persistence.mysql.storageClassName=tu-clase-de-almacenamiento
```

El [README del chart](Charts/ghost-on-kubernetes/README.md) cubre todos los valores, TLS, alta disponibilidad, actualizaciones y solución de problemas. Los [ejemplos del chart](Charts/ghost-on-kubernetes/examples) incluyen archivos de valores listos para producción, alta disponibilidad, MySQL externo y TLS manual.

### Kustomize o manifests simples

Clona el repositorio, revisa los valores de ejemplo y aplica un overlay de Kustomize:

```bash
git clone https://github.com/sredevopsorg/ghost-on-kubernetes.git
cd ghost-on-kubernetes
kubectl kustomize deploy/overlays/production   # revisa los recursos generados
kubectl apply -k deploy/overlays/production    # aplícalos
```

Los manifests base están en [deploy/base](deploy/base), con overlays de ejemplo en [deploy/overlays](deploy/overlays) y componentes reutilizables en [deploy/components](deploy/components). También puedes aplicar la base con `kubectl apply -k deploy/` o aplicar los archivos individualmente. Consulta la [guía de despliegue](deploy/README.md) para el catálogo de overlays y componentes, el orden de aplicación directa y las instrucciones de previsualización local.

## Imágenes y seguridad

Todas las variantes se publican en `ghcr.io/sredevopsorg/ghost-on-kubernetes`. Las variantes de desarrollo y compatible con Docker añaden un sufijo a cada etiqueta.

| Dockerfile | Sufijo de etiqueta | Uso |
| :--------- | :----------------- | :-- |
| [Dockerfile](Dockerfile) | ninguno | Imagen de producción para Kubernetes |
| [Dockerfile-dev.dockerfile](Dockerfile-dev.dockerfile) | `-dev` | Modo desarrollo con soporte para SQLite, para pruebas locales |
| [Dockerfile-docker.dockerfile](Dockerfile-docker.dockerfile) | `-docker` | Modo producción con soporte para SQLite, rutas de Docker Hub (`/var/lib/ghost`) y uso fuera de Kubernetes |

Las imágenes se construyen sobre Node 26 y se ejecutan en Google Distroless Debian 13 (Node.js 26). Ghost se instala desde el tarball oficial de la versión, fijado por versión y SHA-256, con las dependencias del lockfile podado de Ghost. Node 26 ya no incluye Corepack, por lo que la construcción instala una versión fijada de Corepack. Las dependencias necesarias solo durante la construcción no llegan a la imagen final.

Valores de seguridad predeterminados:

* Los contenedores de Ghost y MySQL se ejecutan como UID 65532 sin privilegios en los despliegues de Kubernetes incluidos.
* El entorno Distroless de Ghost no contiene shell ni gestor de paquetes.
* Los manifests base usan contenedores de inicio para asignar la propiedad de los volúmenes; el chart de Helm usa `fsGroup` y ofrece sus contenedores de inicio como opción para los controladores de almacenamiento que no lo aplican.
* Las imágenes se construyen para `amd64` y `arm64`.

La imagen `-docker` se ejecuta como UID/GID 65532 en lugar del UID/GID 1000 de la imagen oficial de Docker Hub. Para reutilizar datos creados por la imagen oficial, ejecuta esta imagen con `--user 1000:1000` o actualiza la propiedad de los archivos. Consulta [SECURITY.md](SECURITY.md) para reportar vulnerabilidades.

## Configuración y guías

| Necesidad | Consulta |
| :-------- | :------- |
| Valores de Helm, TLS, alta disponibilidad, actualizaciones | [README del chart de Helm](Charts/ghost-on-kubernetes/README.md) |
| Kustomize, overlays, aplicación directa de manifests, previsualización local | [Guía de despliegue](deploy/README.md) |
| Caché de Valkey/Redis y endpoints de caché externos | [Guía de Valkey](docs/VALKEY_SETUP.md) |
| Secrets de configuración de Ghost de ejemplo | [examples/](examples) |
| Toda la documentación | [Índice de documentación](docs/README.md) |
| Contribuir | [CONTRIBUTING.md](CONTRIBUTING.md) |

Para configuraciones de Ghost que no están modeladas por el chart o los manifests, consulta la [documentación oficial de configuración de Ghost](https://ghost.org/docs/config/#custom-configuration-files).

## Licencia y créditos

* Este proyecto está licenciado bajo la Licencia MIT. Consulta [LICENSE](LICENSE).
* Ghost CMS está licenciado bajo la [Licencia MIT](https://github.com/TryGhost/Ghost/blob/main/LICENSE).
* Las imágenes de Node.js y Distroless están licenciadas por sus respectivos propietarios.

## Historial de estrellas

![Historial de estrellas](https://api.star-history.com/svg?repos=sredevopsorg/ghost-on-kubernetes&type=Date&theme=dark)
