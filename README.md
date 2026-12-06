[Español](README.md) | [English](README.en.md) | [Português](README.pt.md)

# piap-ansible

Playbooks y rol de Ansible para convertir servidores Linux propios (físicos o virtuales, on-premise o en cualquier nube) en ordenadores de piap con la imagen oficial `registry.piap.io/piap/node`.

Cada servidor aparece en tu Cuenta, en Mis ordenadores, como un ordenador con la etiqueta Servidor. La guía de referencia es la documentación pública para developers: https://piap.io/developers

## Contenido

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

- Ansible 2.15 o posterior (ansible-core) en la máquina de control y la colección `ansible.posix`:

  ```bash
  ansible-galaxy collection install -r requirements.yml
  ```

- Hosts Debian 12/13, Ubuntu 22.04/24.04 o familia RHEL 8/9/10 (RHEL, Rocky, Alma), `x86_64` o `aarch64`, con acceso por SSH y `sudo`.
- Hardware según la documentación: 8 GB de memoria como mínimo (16 GB o más recomendado), 40 GB libres como mínimo y un volumen de 60 GB o más para `/data`.
- Con GPU NVIDIA: 8 GB de memoria de GPU o más y el driver 531 o posterior ya instalado. El rol instala NVIDIA Container Toolkit, no el driver.
- Con GPU AMD o Intel: el driver del kernel (`amdgpu`, `i915` o `xe`) cargado, con `/dev/kfd` (ROCm) y `/dev/dri`. Las variantes `rocm` y `vulkan` solo existen para `x86_64`.
- Red: solo salida por HTTPS (443) hacia `api.piap.io`, `models.piap.io` y `registry.piap.io` (o `staging-*` con `PIAP_NETWORK=lab`), más los repositorios de paquetes de tu distribución, de Docker y de NVIDIA. Ningún puerto de entrada.
- Un token para servidores con los alcances `pull` y `computers` (Cuenta, sección Tokens para servidores).

## Uso

1. Copia el inventario de ejemplo y ajústalo:

   ```bash
   cp -r inventory/example inventory/mi-flota
   ```

2. Guarda el token cifrado con ansible-vault:

   ```bash
   cd inventory/mi-flota/group_vars/piap_nodes
   cp vault.yml.example vault.yml
   ansible-vault encrypt vault.yml
   ansible-vault edit vault.yml   # pon el token en vault_piap_node_token
   cd -
   ```

3. Despliega:

   ```bash
   ansible-playbook -i inventory/mi-flota/hosts.yml site.yml --ask-vault-pass
   ```

4. Comprueba el estado en un host:

   ```bash
   sudo systemctl status piap-node
   sudo docker exec piap-node piap-node status
   curl -s http://127.0.0.1:9090/readyz
   ```

Volver a ejecutar `site.yml` no cambia nada si la configuración no cambió (el rol es idempotente). Cambiar el token, las variables o la versión reinicia el servicio con el apagado ordenado.

## Actualizar

Un host a la vez, esperando `/readyz` antes de seguir con el siguiente:

```bash
ansible-playbook -i inventory/mi-flota/hosts.yml update.yml -e piap_node_version=0.2.0 --ask-vault-pass
```

Para mantener la versión nueva, cámbiala también en `group_vars`. `-e piap_update_serial=3` actualiza de a tres.

## Rotar el token

Como indica la documentación: crea un token nuevo en la Cuenta, actualízalo con `ansible-vault edit`, ejecuta `site.yml` (reinicia los servicios) y revoca el token anterior.

## Quitar

```bash
ansible-playbook -i inventory/mi-flota/hosts.yml remove.yml
ansible-playbook -i inventory/mi-flota/hosts.yml remove.yml -e piap_node_remove_data=true
```

El primero detiene el servicio con apagado ordenado y borra la unidad, la configuración, el token y la credencial del registry, pero conserva `/data` (identidad y modelos). El segundo también borra `/data`: si el servidor vuelve, entra como un ordenador nuevo. Para que deje de aparecer en Mis ordenadores, quítalo desde la Cuenta o revoca el token.

## Ajustes frecuentes

| Necesidad | Variable |
| --- | --- |
| Solo procesador | `piap_node_gpu: false` (por defecto) |
| GPU NVIDIA | `piap_node_gpu: true`, `piap_node_gpu_vendor: nvidia` |
| GPU AMD | `piap_node_gpu: true`, `piap_node_gpu_vendor: amd` (y `piap_node_amd_variant: vulkan` si ROCm no soporta la tarjeta) |
| GPU Intel | `piap_node_gpu: true`, `piap_node_gpu_vendor: intel` |
| Horario | `piap_node_env: {PIAP_HOURS: "20:00-08:00", PIAP_DAYS: "1-5", TZ: UTC}` |
| Servidor compartido con otros programas | `piap_node_env: {PIAP_MAX_MEMORY_PERCENT: "50", PIAP_YIELD: "on"}` |
| Proxy de salida | `piap_node_https_proxy: http://proxy.internal:3128`, `piap_node_no_proxy: localhost,127.0.0.1,.internal` |
| Laboratorio | `piap_node_env: {PIAP_NETWORK: lab}` (con un token del laboratorio) |
| Datos en un disco propio | `piap_node_data_volume: /srv/piap-data` |

Todas las variables están en [roles/piap_node/README.md](roles/piap_node/README.md).

## Validación

Sin instalar Ansible, con Docker:

```bash
./scripts/lint.sh
```

Ejecuta `yamllint`, `ansible-lint` (perfil `production`) y `ansible-playbook --syntax-check` de los tres playbooks en un contenedor `python:3.12-slim`.

## Seguridad

- El token solo existe cifrado con ansible-vault en el repositorio y, en el host, en `/etc/piap/token` legible solo por el usuario del contenedor (65532). Las tareas que lo manejan usan `no_log`.
- El contenedor corre sin root, con sistema de archivos de solo lectura y sin capacidades extra, como indica la documentación.
- El rol no abre puertos de entrada ni toca el firewall del host. El puerto 9090 se publica solo en `127.0.0.1`.
- Pon los servidores en una red o VLAN aparte de tus sistemas internos.

## Pendientes (TODO)

Cosas que la documentación pública no especifica y que este repositorio deja abiertas:

- TODO: la documentación no publica la lista de versiones de la imagen más allá de `0.1.0`; revisa la versión vigente antes de fijar `piap_node_version`.
- TODO: la documentación de GPU no indica cómo instalar el driver de NVIDIA, de AMD ni de Intel en cada distribución; el rol solo comprueba que el driver esté presente.
- TODO: la documentación muestra Docker y Podman, pero solo da comandos para Docker; el rol no soporta Podman.
- TODO: la documentación recomienda verificar la firma de la imagen con cosign; el rol no lo hace todavía.

## Licencia

Apache-2.0. Ver [LICENSE](LICENSE).
