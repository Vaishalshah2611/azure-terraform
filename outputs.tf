output "app_url" {
  description = "Demo app public URL"
  value       = "http://${azurerm_container_group.app.fqdn}:5000"
}

output "app_ip" {
  description = "Demo app public IP"
  value       = azurerm_container_group.app.ip_address
}

output "log_analytics_workspace_id" {
  description = "Log Analytics workspace ID (GUID) — use this in connectors.yaml workspace_id"
  value       = azurerm_log_analytics_workspace.main.workspace_id
}

output "log_analytics_workspace_resource_id" {
  description = "Log Analytics workspace full Azure resource ID"
  value       = azurerm_log_analytics_workspace.main.id
}

output "application_insights_connection_string" {
  description = "Application Insights connection string for the demo app"
  value       = azurerm_application_insights.main.connection_string
  sensitive   = true
}

output "application_insights_instrumentation_key" {
  description = "Application Insights instrumentation key"
  value       = azurerm_application_insights.main.instrumentation_key
  sensitive   = true
}

output "acr_login_server" {
  description = "ACR login server for docker push"
  value       = azurerm_container_registry.main.login_server
}

output "acr_admin_username" {
  description = "ACR admin username"
  value       = azurerm_container_registry.main.admin_username
}

output "acr_admin_password" {
  description = "ACR admin password"
  value       = azurerm_container_registry.main.admin_password
  sensitive   = true
}

output "connectors_yaml_snippet" {
  description = "Copy this into connector-layer/connectors.yaml to enable Azure Monitor"
  value       = <<-YAML
    azure_monitor:
      enabled: true
      supports: [logs, alerts, monitors]
      config:
        tenant_id: $${AZURE_TENANT_ID}
        client_id: $${AZURE_CLIENT_ID}
        client_secret: $${AZURE_CLIENT_SECRET}
        subscription_id: ${var.subscription_id}
        workspace_id: ${azurerm_log_analytics_workspace.main.workspace_id}
  YAML
}
