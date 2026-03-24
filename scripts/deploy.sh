#!/bin/bash
# Full deploy: terraform init → apply → build → push → restart container
# Run once from scratch to get everything up.

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TERRAFORM_DIR="$(dirname "$SCRIPT_DIR")"

echo "========================================"
echo " OpsFabric Azure Demo — Full Deploy"
echo "========================================"

cd "$TERRAFORM_DIR"

echo ""
echo "=== Step 1: terraform init ==="
terraform init

echo ""
echo "=== Step 2: terraform apply ==="
terraform apply -auto-approve

echo ""
echo "=== Step 3: Build & push Docker image ==="
bash "$SCRIPT_DIR/build_push.sh"

echo ""
echo "=== Step 4: Restart container to pull new image ==="
az container restart --name demoapp --resource-group opsfabric-demo

echo ""
echo "=== Step 5: Print outputs ==="
terraform output

echo ""
echo "========================================"
echo " Deploy complete!"
echo "========================================"
echo ""
echo "Next steps:"
echo "  1. Copy workspace_id from outputs above into connector-layer/connectors.yaml"
echo "  2. Set env vars: AZURE_TENANT_ID, AZURE_CLIENT_ID, AZURE_CLIENT_SECRET"
echo "  3. Set azure_monitor.enabled: true in connectors.yaml"
echo "  4. Restart opsfabric + alarm-fabric"
echo "  5. Hit http://<app_url>/load to trigger errors"
echo "  6. Watch OpsFabric receive the alert and do RCA"
