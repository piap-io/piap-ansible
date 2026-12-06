[Español](README.md) | [English](README.en.md) | [Português](README.pt.md)

# Role `piap_node`

Instala o Docker e executa a imagem oficial do piap (`registry.piap.io/piap/node`) como um contêiner gerenciado pelo systemd, com as opções da documentação para developers.

## O que faz

1. Valida o token (`piap_st_...`), o sistema (Debian/Ubuntu ou família RHEL, `x86_64` ou `aarch64`) e a variante (`rocm` e `vulkan` somente em `x86_64`).
2. Ativa o NTP com `timedatectl` (sessões com relógio defasado são rejeitadas).
3. Instala o Docker Engine a partir do repositório oficial do Docker (`piap_node_install_docker`).
4. Com proxy (`piap_node_https_proxy`), adiciona um drop-in do systemd para que o Docker baixe a imagem pelo proxy e passa `HTTPS_PROXY`/`NO_PROXY` ao contêiner.
5. GPU:
   - NVIDIA: verifica com `nvidia-smi` que o driver é 531 ou posterior (não instala drivers), instala o NVIDIA Container Toolkit e executa `nvidia-ctk runtime configure --runtime=docker` se o Docker ainda não tiver o runtime.
   - AMD (`rocm` ou `vulkan`) e Intel (`vulkan`): verifica `/dev/kfd` e `/dev/dri`, lê os GID dos grupos `video` e `render` do host e, com SELinux ativo, habilita `container_use_devices`.
6. Grava o token em `/etc/piap/token` (dono 65532, modo 0400, sem mostrá-lo na saída) e as variáveis não secretas em `/etc/piap/node.env`.
7. Se a imagem não estiver no host, faz login no registry com `docker login registry.piap.io -u token --password-stdin` e a baixa. Assim uma reinicialização não baixa de novo (limite diário de downloads).
8. Instala a unidade `piap-node.service` e a inicia. O contêiner roda com `--read-only --tmpfs /tmp`, `--stop-timeout 90`, o volume `piap-data` em `/data`, `PIAP_TOKEN_FILE`, `--gpus all` (NVIDIA) ou `--device` e `--group-add` (AMD e Intel), e a porta 9090 somente em `127.0.0.1`. O systemd reinicia o contêiner exceto com os códigos 2 e 3.

Mudanças no token, nas variáveis ou na versão reiniciam o serviço com o handler `Restart piap-node`; o desligamento ordenado devolve à rede os pedidos em andamento.

## Variáveis

| Variável | Padrão | O que faz |
| --- | --- | --- |
| `piap_node_token` | `""` (obrigatória) | Token para servidores com `pull` e `computers`. Defina-o com ansible-vault. |
| `piap_node_image_repository` | `registry.piap.io/piap/node` | Repositório da imagem. |
| `piap_node_version` | `0.1.0` | Versão fixa; a tag é `<version>-<variante>`. Vazio usa a tag flutuante. |
| `piap_node_gpu` | `false` | Usa GPU. |
| `piap_node_gpu_vendor` | `nvidia` | `nvidia` (variante `cuda`), `amd` (`rocm`) ou `intel` (`vulkan`). Com GPU define `PIAP_ACCELERATION` com a marca, como o chart. |
| `piap_node_amd_variant` | `rocm` | `vulkan` para placas AMD que o ROCm não suporta. |
| `piap_node_name` | nome curto do host | `PIAP_NAME` em Meus computadores. |
| `piap_node_env` | `{}` | Variáveis documentadas do contêiner (`PIAP_NETWORK`, `PIAP_MODELS`, `PIAP_MAX_MEMORY_PERCENT`, `PIAP_DISK_GB`, `PIAP_MAX_CONCURRENT`, `PIAP_DAILY_TOKENS`, `PIAP_HOURS`, `PIAP_DAYS`, `TZ`, `PIAP_YIELD`, `PIAP_OWN_USE`, `PIAP_NETWORKS`, `PIAP_LOCATION`, `PIAP_REGION`, `PIAP_GRACE_SECONDS`, `PIAP_LOG_FORMAT`, `PIAP_LOG_LEVEL`, `PIAP_ACCELERATION`, `HSA_OVERRIDE_GFX_VERSION`, `ROCR_VISIBLE_DEVICES`, `GGML_VK_VISIBLE_DEVICES`). |
| `piap_node_https_proxy` / `piap_node_no_proxy` | `""` | Proxy HTTPS de saída para o contêiner e para o Docker. |
| `piap_node_data_volume` | `piap-data` | Volume do Docker ou caminho absoluto do host (criado com dono 65532) para `/data`. Deve ter 60 GB ou mais. |
| `piap_node_container_name` / `piap_node_service_name` | `piap-node` | Nomes do contêiner e da unidade. |
| `piap_node_stop_timeout` | `90` | `--stop-timeout`; a unidade espera mais 30 segundos. Se você aumentar `PIAP_GRACE_SECONDS`, aumente este também. |
| `piap_node_publish_metrics` / `piap_node_metrics_bind` | `true` / `127.0.0.1:9090:9090` | Publica saúde, estado e métricas somente na interface local (ou na sua rede de monitoramento). |
| `piap_node_install_docker` | `true` | Instala o Docker. Defina como `false` se você já o administra. |
| `piap_node_install_nvidia_toolkit` | `true` | Instala o NVIDIA Container Toolkit com GPU NVIDIA. |
| `piap_node_nvidia_min_driver` | `531` | Versão mínima do driver. |
| `piap_node_enable_ntp` | `true` | Ativa o NTP. |
| `piap_node_wait_ready` | `false` | Aguarda o `/readyz` após iniciar (o playbook de atualização o ativa). |
| `piap_node_remove_data` | `false` | O playbook de remoção também elimina `/data`. |

## Pontos de entrada

- `tasks/main.yml`: instalação e execução (idempotente).
- `tasks/remove.yml`: para o serviço com desligamento ordenado, apaga a unidade, `/etc/piap` e a credencial do registry e, opcionalmente, o volume.
