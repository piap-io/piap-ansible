#!/usr/bin/env bash
# Runs yamllint, ansible-lint and ansible-playbook --syntax-check inside a
# python:3.12 container, so no local Ansible install is needed.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
IMAGE="${LINT_IMAGE:-python:3.12-slim}"

docker run --rm -v "$ROOT":/w -w /w "$IMAGE" bash -euo pipefail -c '
  if ! command -v ansible-lint > /dev/null; then
    pip install --quiet --no-cache-dir "ansible>=11,<13" "ansible-lint>=25" yamllint
  fi
  ansible-galaxy collection install -r requirements.yml -p collections > /dev/null
  yamllint .
  ansible-lint
  for playbook in site.yml update.yml remove.yml; do
    ansible-playbook --syntax-check "$playbook"
  done
'
