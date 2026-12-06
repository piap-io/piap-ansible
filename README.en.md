[Español](README.md) | [English](README.en.md) | [Português](README.pt.md)

# piap-ansible

Ansible playbooks and role to turn your own Linux servers (physical or virtual, on-premises or in any cloud) into piap computers with the official image `registry.piap.io/piap/node`.

Each server appears in your Account, under My computers, as a computer with the Server label. The reference guide is the public documentation for developers: https://piap.io/developers

## Contents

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

## Requirements

- Ansible 2.15 or later (ansible-core) on the control machine and the `ansible.posix` collection:

  ```bash
  ansible-galaxy collection install -r requirements.yml
  ```

- Debian 12/13, Ubuntu 22.04/24.04 or RHEL 8/9/10 family hosts (RHEL, Rocky, Alma), `x86_64` or `aarch64`, with SSH access and `sudo`.
- Hardware as per the documentation: at least 8 GB of memory (16 GB or more recommended), at least 40 GB free and a volume of 60 GB or more for `/data`.
- With an NVIDIA GPU: 8 GB of GPU memory or more and driver 531 or later already installed. The role installs NVIDIA Container Toolkit, not the driver.
- With an AMD or Intel GPU: the kernel driver (`amdgpu`, `i915` or `xe`) loaded, with `/dev/kfd` (ROCm) and `/dev/dri`. The `rocm` and `vulkan` variants only exist for `x86_64`.
- Network: only outbound HTTPS (443) to `api.piap.io`, `models.piap.io` and `registry.piap.io` (or `staging-*` with `PIAP_NETWORK=lab`), plus the package repositories of your distribution, Docker and NVIDIA. No inbound ports.
- A server token with the `pull` and `computers` scopes (Account, Server tokens section).

## Usage

1. Copy the example inventory and adjust it:

   ```bash
   cp -r inventory/example inventory/mi-flota
   ```

2. Store the token encrypted with ansible-vault:

   ```bash
   cd inventory/mi-flota/group_vars/piap_nodes
   cp vault.yml.example vault.yml
   ansible-vault encrypt vault.yml
   ansible-vault edit vault.yml   # pon el token en vault_piap_node_token
   cd -
   ```

3. Deploy:

   ```bash
   ansible-playbook -i inventory/mi-flota/hosts.yml site.yml --ask-vault-pass
   ```

4. Check the status on a host:

   ```bash
   sudo systemctl status piap-node
   sudo docker exec piap-node piap-node status
   curl -s http://127.0.0.1:9090/readyz
   ```

Running `site.yml` again changes nothing if the configuration did not change (the role is idempotent). Changing the token, the variables or the version restarts the service with a graceful shutdown.

## Update

One host at a time, waiting for `/readyz` before moving on to the next one:

```bash
ansible-playbook -i inventory/mi-flota/hosts.yml update.yml -e piap_node_version=0.2.0 --ask-vault-pass
```

To keep the new version, also change it in `group_vars`. `-e piap_update_serial=3` updates three at a time.

## Rotate the token

As the documentation says: create a new token in the Account, update it with `ansible-vault edit`, run `site.yml` (it restarts the services) and revoke the previous token.

## Remove

```bash
ansible-playbook -i inventory/mi-flota/hosts.yml remove.yml
ansible-playbook -i inventory/mi-flota/hosts.yml remove.yml -e piap_node_remove_data=true
```

The first one stops the service with a graceful shutdown and deletes the unit, the configuration, the token and the registry credential, but keeps `/data` (identity and models). The second one also deletes `/data`: if the server comes back, it joins as a new computer. To stop it from appearing in My computers, remove it from the Account or revoke the token.

## Common settings

| Need | Variable |
| --- | --- |
| Processor only | `piap_node_gpu: false` (default) |
| NVIDIA GPU | `piap_node_gpu: true`, `piap_node_gpu_vendor: nvidia` |
| AMD GPU | `piap_node_gpu: true`, `piap_node_gpu_vendor: amd` (and `piap_node_amd_variant: vulkan` if ROCm does not support the card) |
| Intel GPU | `piap_node_gpu: true`, `piap_node_gpu_vendor: intel` |
| Schedule | `piap_node_env: {PIAP_HOURS: "20:00-08:00", PIAP_DAYS: "1-5", TZ: UTC}` |
| Server shared with other programs | `piap_node_env: {PIAP_MAX_MEMORY_PERCENT: "50", PIAP_YIELD: "on"}` |
| Outbound proxy | `piap_node_https_proxy: http://proxy.internal:3128`, `piap_node_no_proxy: localhost,127.0.0.1,.internal` |
| Lab | `piap_node_env: {PIAP_NETWORK: lab}` (with a lab token) |
| Data on a dedicated disk | `piap_node_data_volume: /srv/piap-data` |

All the variables are in [roles/piap_node/README.md](roles/piap_node/README.en.md).

## Validation

Without installing Ansible, with Docker:

```bash
./scripts/lint.sh
```

Runs `yamllint`, `ansible-lint` (`production` profile) and `ansible-playbook --syntax-check` of the three playbooks in a `python:3.12-slim` container.

## Security

- The token only exists encrypted with ansible-vault in the repository and, on the host, in `/etc/piap/token`, readable only by the container user (65532). The tasks that handle it use `no_log`.
- The container runs without root, with a read-only file system and no extra capabilities, as the documentation indicates.
- The role does not open inbound ports or touch the host firewall. Port 9090 is published only on `127.0.0.1`.
- Put the servers on a network or VLAN separate from your internal systems.

## Pending (TODO)

Things the public documentation does not specify and that this repository leaves open:

- TODO: the documentation does not publish the list of image versions beyond `0.1.0`; check the current version before pinning `piap_node_version`.
- TODO: the GPU documentation does not say how to install the NVIDIA, AMD or Intel driver on each distribution; the role only checks that the driver is present.
- TODO: the documentation shows Docker and Podman, but only gives commands for Docker; the role does not support Podman.
- TODO: the documentation recommends verifying the image signature with cosign; the role does not do it yet.

## License

Apache-2.0. See [LICENSE](LICENSE).
