[Español](README.md) | [English](README.en.md) | [Português](README.pt.md)

# Role `piap_node`

Installs Docker and runs the official piap image (`registry.piap.io/piap/node`) as a container managed by systemd, with the options from the documentation for developers.

## What it does

1. Validates the token (`piap_st_...`), the system (Debian/Ubuntu or RHEL family, `x86_64` or `aarch64`) and the variant (`rocm` and `vulkan` only on `x86_64`).
2. Enables NTP with `timedatectl` (sessions with a skewed clock are rejected).
3. Installs Docker Engine from Docker's official repository (`piap_node_install_docker`).
4. With a proxy (`piap_node_https_proxy`), adds a systemd drop-in so Docker downloads the image through the proxy and passes `HTTPS_PROXY`/`NO_PROXY` to the container.
5. GPU:
   - NVIDIA: checks with `nvidia-smi` that the driver is 531 or later (it does not install drivers), installs NVIDIA Container Toolkit and runs `nvidia-ctk runtime configure --runtime=docker` if Docker does not have the runtime yet.
   - AMD (`rocm` or `vulkan`) and Intel (`vulkan`): checks `/dev/kfd` and `/dev/dri`, reads the GIDs of the host's `video` and `render` groups and, with SELinux enabled, turns on `container_use_devices`.
6. Writes the token to `/etc/piap/token` (owner 65532, mode 0400, without showing it in the output) and the non-secret variables to `/etc/piap/node.env`.
7. If the image is not on the host, logs in to the registry with `docker login registry.piap.io -u token --password-stdin` and downloads it. This way a restart does not download it again (daily download cap).
8. Installs the `piap-node.service` unit and starts it. The container runs with `--read-only --tmpfs /tmp`, `--stop-timeout 90`, the `piap-data` volume at `/data`, `PIAP_TOKEN_FILE`, `--gpus all` (NVIDIA) or `--device` and `--group-add` (AMD and Intel), and port 9090 only on `127.0.0.1`. systemd restarts the container except with exit codes 2 and 3.

Changes to the token, the variables or the version restart the service with the `Restart piap-node` handler; the graceful shutdown returns in-progress requests to the network.

## Variables

| Variable | Default | What it does |
| --- | --- | --- |
| `piap_node_token` | `""` (required) | Server token with `pull` and `computers`. Define it with ansible-vault. |
| `piap_node_image_repository` | `registry.piap.io/piap/node` | Image repository. |
| `piap_node_version` | `0.1.0` | Pinned version; the tag is `<version>-<variante>`. Empty uses the floating tag. |
| `piap_node_gpu` | `false` | Uses the GPU. |
| `piap_node_gpu_vendor` | `nvidia` | `nvidia` (`cuda` variant), `amd` (`rocm`) or `intel` (`vulkan`). With a GPU it sets `PIAP_ACCELERATION` to the brand, like the chart. |
| `piap_node_amd_variant` | `rocm` | `vulkan` for AMD cards that ROCm does not support. |
| `piap_node_name` | short host name | `PIAP_NAME` in My computers. |
| `piap_node_env` | `{}` | Documented container variables (`PIAP_NETWORK`, `PIAP_MODELS`, `PIAP_MAX_MEMORY_PERCENT`, `PIAP_DISK_GB`, `PIAP_MAX_CONCURRENT`, `PIAP_DAILY_TOKENS`, `PIAP_HOURS`, `PIAP_DAYS`, `TZ`, `PIAP_YIELD`, `PIAP_OWN_USE`, `PIAP_NETWORKS`, `PIAP_LOCATION`, `PIAP_REGION`, `PIAP_GRACE_SECONDS`, `PIAP_LOG_FORMAT`, `PIAP_LOG_LEVEL`, `PIAP_ACCELERATION`, `HSA_OVERRIDE_GFX_VERSION`, `ROCR_VISIBLE_DEVICES`, `GGML_VK_VISIBLE_DEVICES`). |
| `piap_node_https_proxy` / `piap_node_no_proxy` | `""` | Outbound HTTPS proxy for the container and for Docker. |
| `piap_node_data_volume` | `piap-data` | Docker volume or absolute host path (created with owner 65532) for `/data`. Must be 60 GB or more. |
| `piap_node_container_name` / `piap_node_service_name` | `piap-node` | Names of the container and the unit. |
| `piap_node_stop_timeout` | `90` | `--stop-timeout`; the unit waits 30 more seconds. If you raise `PIAP_GRACE_SECONDS`, raise this too. |
| `piap_node_publish_metrics` / `piap_node_metrics_bind` | `true` / `127.0.0.1:9090:9090` | Publishes health, status and metrics only on the local interface (or on your monitoring network). |
| `piap_node_install_docker` | `true` | Installs Docker. Set it to `false` if you already manage it. |
| `piap_node_install_nvidia_toolkit` | `true` | Installs NVIDIA Container Toolkit with an NVIDIA GPU. |
| `piap_node_nvidia_min_driver` | `531` | Minimum driver version. |
| `piap_node_enable_ntp` | `true` | Enables NTP. |
| `piap_node_wait_ready` | `false` | Waits for `/readyz` after starting (the update playbook turns it on). |
| `piap_node_remove_data` | `false` | The removal playbook also deletes `/data`. |

## Entry points

- `tasks/main.yml`: installation and execution (idempotent).
- `tasks/remove.yml`: stops the service with a graceful shutdown, deletes the unit, `/etc/piap` and the registry credential, and optionally the volume.
