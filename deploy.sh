#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"

VERSION=${1:?Использование: bash deploy.sh VERSION}
stack=${STACK_NAME:-melnikov-10}
registry=localhost:6010
registry_container=melnikov-10-registry
image="$registry/melnikov-10/probe:$VERSION"

if [[ $(docker info --format '{{.Swarm.LocalNodeState}}') != active ]]; then
  docker swarm init --advertise-addr "${SWARM_ADDRESS:-eth0}" >/dev/null
fi
if ! docker container inspect "$registry_container" >/dev/null 2>&1; then
  docker run -d --restart unless-stopped --name "$registry_container" \
    -p 127.0.0.1:6010:5000 \
    -v melnikov-10-registry:/var/lib/registry registry:2
elif [[ $(docker inspect --format '{{.State.Running}}' "$registry_container") != true ]]; then
  docker start "$registry_container"
fi
curl -fsS --retry 20 --retry-all-errors --retry-delay 1 "http://$registry/v2/"
docker build --provenance=false --build-arg "VERSION=$VERSION" -t "$image" .
docker push "$image"
VERSION="$VERSION" docker stack deploy -c stack.yaml "$stack"
deployed=$(docker service inspect "${stack}_web" -f '{{.Spec.TaskTemplate.ContainerSpec.Image}}')
[[ $deployed == "$image" || $deployed == "$image@"* ]]
for ((i = 0; i < 60; i++)); do
  state=$(docker service inspect "${stack}_web" -f '{{if .UpdateStatus}}{{.UpdateStatus.State}}{{end}}')
  replicas=$(docker stack services "$stack" --format '{{.Name}} {{.Replicas}}')
  if [[ $state == rollback_* || $state == paused ]]; then
    echo "Swarm остановил обновление: $state" >&2
    exit 1
  fi
  if [[ -z $state || $state == completed ]] &&
     grep -Fxq "${stack}_web 3/3" <<< "$replicas" &&
     body=$(curl -fsS -m 2 http://127.0.0.1:8030/me 2>/dev/null) &&
     [[ $body == *\"version\":\""$VERSION"\"* ]] &&
     curl -fsS -m 2 http://127.0.0.1:8030/notes 2>/dev/null; then
    exit 0
  fi
  sleep 2
done
echo 'Сервис не подтвердил новую версию за отведённое время.' >&2
exit 1
