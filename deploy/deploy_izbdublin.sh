#!/usr/bin/env bash
# Deploy FastGlass alongside classic HiGlass on izbdublin.izb.unibe.ch
# at https://higlass.izb.unibe.ch/fastglass/
#
# Run this script as user `higlass` on izbdublin (where Colima + nginx-proxy run):
#   curl -fsSL https://raw.githubusercontent.com/meisterpeter/fastglass/main/deploy/deploy_izbdublin.sh | bash
set -euo pipefail

export PATH="/usr/local/bin:/opt/homebrew/bin:$PATH"

# Bypass broken Docker Desktop credsStore entries when running under Colima
TMP_DCFG=$(mktemp -d /tmp/fg_dcfg.XXXXXX)
trap 'rm -rf "$TMP_DCFG"' EXIT
printf '{}' > "${TMP_DCFG}/config.json"
export DOCKER_CONFIG="${TMP_DCFG}"
if [ -S "${HOME}/.colima/default/docker.sock" ]; then
  export DOCKER_HOST="unix://${HOME}/.colima/default/docker.sock"
fi

REPO_URL="https://github.com/meisterpeter/fastglass.git"
INSTALL_DIR="${HOME}/fastglass"
DATA_DIR="${HOME}/fastglass-data"
CACHE_DIR="${HOME}/fastglass-cache"
HIGLASS_UPLOADS="${HOME}/hg-data/media/uploads"

mkdir -p "${DATA_DIR}" "${CACHE_DIR}/uploads" "${CACHE_DIR}/genomes"

if [ -d "${INSTALL_DIR}/.git" ]; then
  echo "Updating ${INSTALL_DIR}..."
  git -C "${INSTALL_DIR}" fetch --all --prune
  git -C "${INSTALL_DIR}" reset --hard origin/main
else
  echo "Cloning ${REPO_URL} into ${INSTALL_DIR}..."
  git clone "${REPO_URL}" "${INSTALL_DIR}"
fi

echo "Building fastglass:latest Docker image..."
docker build -t fastglass:latest "${INSTALL_DIR}"

echo "Restarting fastglass-container behind nginx-proxy at higlass.izb.unibe.ch/fastglass/ ..."
docker rm -f fastglass-container 2>/dev/null || true

EXTRA_MOUNTS=()
if [ -d "${HIGLASS_UPLOADS}" ]; then
  EXTRA_MOUNTS+=(-v "${HIGLASS_UPLOADS}:/data/higlass-uploads:ro")
fi
if [ -d "${HOME}/data" ]; then
  EXTRA_MOUNTS+=(-v "${HOME}/data:/data/reference-data:ro")
fi

docker run -d \
  --name fastglass-container \
  --restart unless-stopped \
  -e VIRTUAL_HOST=higlass.izb.unibe.ch \
  -e VIRTUAL_PATH=/fastglass/ \
  -e VIRTUAL_DEST=/ \
  -e VIRTUAL_PORT=8765 \
  -e FASTGLASS_ROOT=/data \
  -e FASTGLASS_UPLOAD_DIR=/cache/uploads \
  -e FASTGLASS_GENOME_CACHE=/cache/genomes \
  -v "${DATA_DIR}:/data/fastglass" \
  -v "${CACHE_DIR}:/cache" \
  "${EXTRA_MOUNTS[@]}" \
  fastglass:latest

echo "Waiting for FastGlass + nginx-proxy reload..."
sleep 3
docker ps --filter "name=fastglass-container" --format "table {{.Names}}\t{{.Status}}\t{{.Ports}}"
echo "Health check (ignoring self-signed cert if applicable):"
curl -sk "https://higlass.izb.unibe.ch/fastglass/api/health" || true
echo ""
echo "Done! Open https://higlass.izb.unibe.ch/fastglass/"
