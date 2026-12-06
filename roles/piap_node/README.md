[Español](README.md) | [English](README.en.md) | [Português](README.pt.md)

# Rol `piap_node`

Instala Docker y ejecuta la imagen oficial de piap (`registry.piap.io/piap/node`) como un contenedor administrado por systemd, con las opciones de la documentación para developers.

## Qué hace

1. Valida el token (`piap_st_...`), el sistema (Debian/Ubuntu o familia RHEL, `x86_64` o `aarch64`) y la variante (`rocm` y `vulkan` solo en `x86_64`).
2. Activa NTP con `timedatectl` (las sesiones con reloj desfasado se rechazan).
3. Instala Docker Engine desde el repositorio oficial de Docker (`piap_node_install_docker`).
4. Con proxy (`piap_node_https_proxy`), agrega un drop-in de systemd para que Docker descargue la imagen por el proxy y pasa `HTTPS_PROXY`/`NO_PROXY` al contenedor.
5. GPU:
   - NVIDIA: comprueba con `nvidia-smi` que el driver es 531 o posterior (no instala drivers), instala NVIDIA Container Toolkit y ejecuta `nvidia-ctk runtime configure --runtime=docker` si Docker aún no tiene el runtime.
   - AMD (`rocm` o `vulkan`) e Intel (`vulkan`): comprueba `/dev/kfd` y `/dev/dri`, lee los GID de los grupos `video` y `render` del host y, con SELinux activo, habilita `container_use_devices`.
6. Escribe el token en `/etc/piap/token` (dueño 65532, modo 0400, sin mostrarlo en la salida) y las variables no secretas en `/etc/piap/node.env`.
7. Si la imagen no está en el host, entra al registry con `docker login registry.piap.io -u token --password-stdin` y la descarga. Así un reinicio no vuelve a descargar (tope diario de descargas).
8. Instala la unidad `piap-node.service` y la arranca. El contenedor corre con `--read-only --tmpfs /tmp`, `--stop-timeout 90`, el volumen `piap-data` en `/data`, `PIAP_TOKEN_FILE`, `--gpus all` (NVIDIA) o `--device` y `--group-add` (AMD e Intel), y el puerto 9090 solo en `127.0.0.1`. systemd reinicia el contenedor salvo con los códigos 2 y 3.

Cambios en el token, en las variables o en la versión reinician el servicio con el handler `Restart piap-node`; el apagado ordenado devuelve los pedidos en curso a la red.

## Variables

| Variable | Por defecto | Qué hace |
| --- | --- | --- |
| `piap_node_token` | `""` (obligatoria) | Token para servidores con `pull` y `computers`. Defínelo con ansible-vault. |
| `piap_node_image_repository` | `registry.piap.io/piap/node` | Repositorio de la imagen. |
| `piap_node_version` | `0.1.0` | Versión fija; el tag es `<version>-<variante>`. Vacío usa el tag flotante. |
| `piap_node_gpu` | `false` | Usa GPU. |
| `piap_node_gpu_vendor` | `nvidia` | `nvidia` (variante `cuda`), `amd` (`rocm`) o `intel` (`vulkan`). Con GPU define `PIAP_ACCELERATION` con la marca, como el chart. |
| `piap_node_amd_variant` | `rocm` | `vulkan` para tarjetas AMD que ROCm no soporta. |
| `piap_node_name` | nombre corto del host | `PIAP_NAME` en Mis ordenadores. |
| `piap_node_env` | `{}` | Variables documentadas del contenedor (`PIAP_NETWORK`, `PIAP_MODELS`, `PIAP_MAX_MEMORY_PERCENT`, `PIAP_DISK_GB`, `PIAP_MAX_CONCURRENT`, `PIAP_DAILY_TOKENS`, `PIAP_HOURS`, `PIAP_DAYS`, `TZ`, `PIAP_YIELD`, `PIAP_OWN_USE`, `PIAP_NETWORKS`, `PIAP_LOCATION`, `PIAP_REGION`, `PIAP_GRACE_SECONDS`, `PIAP_LOG_FORMAT`, `PIAP_LOG_LEVEL`, `PIAP_ACCELERATION`, `HSA_OVERRIDE_GFX_VERSION`, `ROCR_VISIBLE_DEVICES`, `GGML_VK_VISIBLE_DEVICES`). |
| `piap_node_https_proxy` / `piap_node_no_proxy` | `""` | Proxy HTTPS de salida para el contenedor y para Docker. |
| `piap_node_data_volume` | `piap-data` | Volumen de Docker o ruta absoluta del host (se crea con dueño 65532) para `/data`. Debe tener 60 GB o más. |
| `piap_node_container_name` / `piap_node_service_name` | `piap-node` | Nombres del contenedor y de la unidad. |
| `piap_node_stop_timeout` | `90` | `--stop-timeout`; la unidad espera 30 segundos más. Si subes `PIAP_GRACE_SECONDS`, súbelo también. |
| `piap_node_publish_metrics` / `piap_node_metrics_bind` | `true` / `127.0.0.1:9090:9090` | Publica salud, estado y métricas solo en la interfaz local (o en tu red de monitoreo). |
| `piap_node_install_docker` | `true` | Instala Docker. Ponlo en `false` si ya lo administras. |
| `piap_node_install_nvidia_toolkit` | `true` | Instala NVIDIA Container Toolkit con GPU NVIDIA. |
| `piap_node_nvidia_min_driver` | `531` | Versión mínima del driver. |
| `piap_node_enable_ntp` | `true` | Activa NTP. |
| `piap_node_wait_ready` | `false` | Espera `/readyz` tras arrancar (el playbook de actualización lo activa). |
| `piap_node_remove_data` | `false` | El playbook de borrado también elimina `/data`. |

## Puntos de entrada

- `tasks/main.yml`: instalación y ejecución (idempotente).
- `tasks/remove.yml`: detiene el servicio con apagado ordenado, borra la unidad, `/etc/piap` y la credencial del registry, y opcionalmente el volumen.
