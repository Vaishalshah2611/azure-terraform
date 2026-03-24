#!/bin/bash
# Build the demo app Docker image and push it to ACR.
# Run this AFTER terraform apply has created the ACR.

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TERRAFORM_DIR="$(dirname "$SCRIPT_DIR")"
APP_DIR="$TERRAFORM_DIR/app"

echo "=== Getting ACR credentials from Terraform outputs ==="
cd "$TERRAFORM_DIR"

ACR_LOGIN_SERVER=$(terraform output -raw acr_login_server)
ACR_USERNAME=$(terraform output -raw acr_admin_username)
ACR_PASSWORD=$(terraform output -raw acr_admin_password)

if [ -z "$ACR_LOGIN_SERVER" ]; then
  echo "ERROR: Could not get ACR login server. Run 'terraform apply' first."
  exit 1
fi

echo "ACR: $ACR_LOGIN_SERVER"

echo ""
echo "=== Logging into ACR ==="
echo "$ACR_PASSWORD" | docker login "$ACR_LOGIN_SERVER" --username "$ACR_USERNAME" --password-stdin

echo ""
echo "=== Building Docker image ==="
docker build -t "$ACR_LOGIN_SERVER/demoapp:latest" "$APP_DIR"

echo ""
echo "=== Pushing image to ACR ==="
docker push "$ACR_LOGIN_SERVER/demoapp:latest"

echo ""
echo "=== Done ==="
echo "Image pushed: $ACR_LOGIN_SERVER/demoapp:latest"
echo ""
echo "Now restart the container to pick up the new image:"
echo "  az container restart --name demoapp --resource-group opsfabric-demo"
