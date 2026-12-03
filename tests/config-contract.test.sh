#!/usr/bin/env bash
# Config contract for the n8n Railway deploy. Run from anywhere.
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
fail=0
ok(){ echo "PASS: $1"; }
no(){ echo "FAIL: $1"; fail=1; }

pin=$(grep -m1 '^FROM n8nio/n8n:' Dockerfile | cut -d: -f2)
[ -n "${pin}" ] && ok "Dockerfile pins ${pin}" || no "no pinned n8n image in Dockerfile"

grep -q "${pin}" README.md && ok "README documents ${pin}" || no "README does not mention ${pin}"

grep -q 'N8N_RUNNERS_TASK_TIMEOUT=300' Dockerfile && ok "runner task timeout kept at 300s" || no "N8N_RUNNERS_TASK_TIMEOUT=300 missing (3.x default drops 300s -> 60s)"

for v in N8N_PERSONALIZATION_ENABLED N8N_ENFORCE_SETTINGS_FILE_PERMISSIONS N8N_RUNNERS_ENABLED; do
  grep -q "${v}" Dockerfile && ok "${v} set" || no "${v} missing from Dockerfile"
done

grep -qE '^[[:space:]]*[[]deploy[.]env[]]' railway.toml && no "[deploy.env] present: Railway ignores it, those vars never apply" || ok "no inert [deploy.env] block"

if grep -q 'healthcheckPath' railway.toml; then
  grep -q '/healthz/readiness' railway.toml && ok "healthcheck advice uses /healthz/readiness" || no "/healthz is liveness only: use /healthz/readiness"
fi

if command -v docker >/dev/null 2>&1; then
  docker compose config >/dev/null 2>&1 && ok "docker-compose.yml is valid" || no "docker-compose.yml is invalid"
  img="${N8N_IMAGE:-n8nio/n8n:${pin}}"
  if docker image inspect "${img}" >/dev/null 2>&1; then
    c="cfgtest-$$"
    docker run -d --name "${c}" "${img}" >/dev/null 2>&1
    probe='fetch("http://127.0.0.1:5678/healthz").then(r=>process.exit(r.ok?0:1)).catch(()=>process.exit(1))'
    for _ in $(seq 1 12); do
      docker exec "${c}" node -e "${probe}" >/dev/null 2>&1 && break
      sleep 5
    done
    if docker exec "${c}" node -e "${probe}" >/dev/null 2>&1; then ok "${img} answers /healthz with 200"; else no "${img} did not answer /healthz"; fi
    docker rm -f "${c}" >/dev/null 2>&1
  else
    echo "SKIP: image ${img} not pulled locally"
  fi
else
  echo "SKIP: docker unavailable"
fi

[ "${fail}" -eq 0 ] && echo "ALL CHECKS PASSED" || echo "CHECKS FAILED"
exit "${fail}"
