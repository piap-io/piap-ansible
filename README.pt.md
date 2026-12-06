[Español](README.md) | [English](README.en.md) | [Português](README.pt.md)

# piap-ansible

Playbooks e role do Ansible para transformar servidores Linux próprios (físicos ou virtuais, on-premise ou em qualquer nuvem) em computadores do piap com a imagem oficial `registry.piap.io/piap/node`.

Cada servidor aparece na sua Conta, em Meus computadores, como um computador com a etiqueta Servidor. O guia de referência é a documentação pública para developers: https://piap.io/developers

## Conteúdo

```
.
├── site.yml                      # instala y arranca el nodo
├── update.yml                    # actualización escalonada a otra versión
├── remove.yml                    # detiene y quita el nodo
├── inventory/example/
│   ├── hosts.yml                 # inventario de ejemplo (CPU, NVIDIA y AMD)
│   └── group_vars/piap_nodes/
│       ├── vars.yml              # ajustes de la flota
│       └── vault.yml.example     # plantilla del token para ansible-vault
├── roles/piap_node/              # el rol (ver su README)
├── requirements.yml              # colección ansible.posix (SELinux)
└── scripts/lint.sh               # yamllint, ansible-lint y syntax-check en Docker
```

## Requisitos

- Ansible 2.15 ou posterior (ansible-core) na máquina de controle e a coleção `ansible.posix`:

  ```bash
  ansible-galaxy collection install -r requirements.yml
  ```

- Hosts Debian 12/13, Ubuntu 22.04/24.04 ou família RHEL 8/9/10 (RHEL, Rocky, Alma), `x86_64` ou `aarch64`, com acesso por SSH e `sudo`.
- Hardware conforme a documentação: no mínimo 8 GB de memória (16 GB ou mais recomendado), no mínimo 40 GB livres e um volume de 60 GB ou mais para `/data`.
- Com GPU NVIDIA: 8 GB de memória de GPU ou mais e o driver 531 ou posterior já instalado. A role instala o NVIDIA Container Toolkit, não o driver.
- Com GPU AMD ou Intel: o driver do kernel (`amdgpu`, `i915` ou `xe`) carregado, com `/dev/kfd` (ROCm) e `/dev/dri`. As variantes `rocm` e `vulkan` só existem para `x86_64`.
- Rede: somente saída por HTTPS (443) para `api.piap.io`, `models.piap.io` e `registry.piap.io` (ou `staging-*` com `PIAP_NETWORK=lab`), além dos repositórios de pacotes da sua distribuição, do Docker e da NVIDIA. Nenhuma porta de entrada.
- Um token para servidores com os escopos `pull` e `computers` (Conta, seção Tokens para servidores).

## Uso

1. Copie o inventário de exemplo e ajuste-o:

   ```bash
   cp -r inventory/example inventory/mi-flota
   ```

2. Guarde o token criptografado com ansible-vault:

   ```bash
   cd inventory/mi-flota/group_vars/piap_nodes
   cp vault.yml.example vault.yml
   ansible-vault encrypt vault.yml
   ansible-vault edit vault.yml   # pon el token en vault_piap_node_token
   cd -
   ```

3. Implante:

   ```bash
   ansible-playbook -i inventory/mi-flota/hosts.yml site.yml --ask-vault-pass
   ```

4. Verifique o estado em um host:

   ```bash
   sudo systemctl status piap-node
   sudo docker exec piap-node piap-node status
   curl -s http://127.0.0.1:9090/readyz
   ```

Executar `site.yml` novamente não muda nada se a configuração não mudou (a role é idempotente). Mudar o token, as variáveis ou a versão reinicia o serviço com o desligamento ordenado.

## Atualizar

Um host por vez, aguardando o `/readyz` antes de seguir para o próximo:

```bash
ansible-playbook -i inventory/mi-flota/hosts.yml update.yml -e piap_node_version=0.2.0 --ask-vault-pass
```

Para manter a versão nova, altere-a também em `group_vars`. `-e piap_update_serial=3` atualiza de três em três.

## Rotacionar o token

Como indica a documentação: crie um token novo na Conta, atualize-o com `ansible-vault edit`, execute `site.yml` (reinicia os serviços) e revogue o token anterior.

## Remover

```bash
ansible-playbook -i inventory/mi-flota/hosts.yml remove.yml
ansible-playbook -i inventory/mi-flota/hosts.yml remove.yml -e piap_node_remove_data=true
```

O primeiro para o serviço com desligamento ordenado e apaga a unidade, a configuração, o token e a credencial do registry, mas mantém `/data` (identidade e modelos). O segundo também apaga `/data`: se o servidor voltar, entra como um computador novo. Para que deixe de aparecer em Meus computadores, remova-o pela Conta ou revogue o token.

## Ajustes frequentes

| Necessidade | Variável |
| --- | --- |
| Somente processador | `piap_node_gpu: false` (padrão) |
| GPU NVIDIA | `piap_node_gpu: true`, `piap_node_gpu_vendor: nvidia` |
| GPU AMD | `piap_node_gpu: true`, `piap_node_gpu_vendor: amd` (e `piap_node_amd_variant: vulkan` se o ROCm não suportar a placa) |
| GPU Intel | `piap_node_gpu: true`, `piap_node_gpu_vendor: intel` |
| Horário | `piap_node_env: {PIAP_HOURS: "20:00-08:00", PIAP_DAYS: "1-5", TZ: UTC}` |
| Servidor compartilhado com outros programas | `piap_node_env: {PIAP_MAX_MEMORY_PERCENT: "50", PIAP_YIELD: "on"}` |
| Proxy de saída | `piap_node_https_proxy: http://proxy.internal:3128`, `piap_node_no_proxy: localhost,127.0.0.1,.internal` |
| Laboratório | `piap_node_env: {PIAP_NETWORK: lab}` (com um token do laboratório) |
| Dados em um disco próprio | `piap_node_data_volume: /srv/piap-data` |

Todas as variáveis estão em [roles/piap_node/README.md](roles/piap_node/README.pt.md).

## Validação

Sem instalar o Ansible, com Docker:

```bash
./scripts/lint.sh
```

Executa `yamllint`, `ansible-lint` (perfil `production`) e `ansible-playbook --syntax-check` dos três playbooks em um contêiner `python:3.12-slim`.

## Segurança

- O token só existe criptografado com ansible-vault no repositório e, no host, em `/etc/piap/token`, legível apenas pelo usuário do contêiner (65532). As tarefas que o manipulam usam `no_log`.
- O contêiner roda sem root, com sistema de arquivos somente leitura e sem capacidades extras, como indica a documentação.
- A role não abre portas de entrada nem mexe no firewall do host. A porta 9090 é publicada somente em `127.0.0.1`.
- Coloque os servidores em uma rede ou VLAN separada dos seus sistemas internos.

## Pendências (TODO)

Coisas que a documentação pública não especifica e que este repositório deixa em aberto:

- TODO: a documentação não publica a lista de versões da imagem além de `0.1.0`; confira a versão vigente antes de fixar `piap_node_version`.
- TODO: a documentação de GPU não indica como instalar o driver da NVIDIA, da AMD nem da Intel em cada distribuição; a role só verifica se o driver está presente.
- TODO: a documentação mostra Docker e Podman, mas só dá comandos para Docker; a role não suporta Podman.
- TODO: a documentação recomenda verificar a assinatura da imagem com cosign; a role ainda não faz isso.

## Licença

Apache-2.0. Ver [LICENSE](LICENSE).
