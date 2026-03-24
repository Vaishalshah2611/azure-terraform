terraform {
  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 3.100"
    }
  }
  required_version = ">= 1.5.0"
}

provider "azurerm" {
  features {}
  subscription_id = var.subscription_id
  client_id       = var.client_id
  client_secret   = var.client_secret
  tenant_id       = var.tenant_id
}

# ---------------------------------------------------------------------------
# Reference existing resource group
# ---------------------------------------------------------------------------

data "azurerm_resource_group" "main" {
  name = var.resource_group_name
}

# ---------------------------------------------------------------------------
# Log Analytics Workspace
# All logs + Application Insights telemetry land here.
# OpsFabric connector queries this workspace via KQL.
# ---------------------------------------------------------------------------

resource "azurerm_log_analytics_workspace" "main" {
  name                = "opsfabric-logs"
  location            = data.azurerm_resource_group.main.location
  resource_group_name = data.azurerm_resource_group.main.name
  sku                 = "PerGB2018"
  retention_in_days   = 30

  tags = {
    project = "opsfabric-demo"
  }
}

# ---------------------------------------------------------------------------
# Application Insights (workspace-based)
# Flask app sends traces, requests, exceptions, and logs here.
# Tables used by connector: AppRequests, AppExceptions, AppTraces.
# ---------------------------------------------------------------------------

resource "azurerm_application_insights" "main" {
  name                = "opsfabric-insights"
  location            = data.azurerm_resource_group.main.location
  resource_group_name = data.azurerm_resource_group.main.name
  workspace_id        = azurerm_log_analytics_workspace.main.id
  application_type    = "web"

  tags = {
    project = "opsfabric-demo"
  }
}

# ---------------------------------------------------------------------------
# Azure Container Registry
# Hosts the demo Flask app Docker image.
# ---------------------------------------------------------------------------

resource "azurerm_container_registry" "main" {
  name                = var.acr_name
  resource_group_name = data.azurerm_resource_group.main.name
  location            = data.azurerm_resource_group.main.location
  sku                 = "Basic"
  admin_enabled       = true

  tags = {
    project = "opsfabric-demo"
  }
}

# ---------------------------------------------------------------------------
# Container Instance — Demo Flask App
# Runs the demo app that generates logs, errors, and slow responses.
# Sends telemetry to Application Insights via SDK.
# ---------------------------------------------------------------------------

resource "azurerm_container_group" "app" {
  name                = "demoapp"
  location            = data.azurerm_resource_group.main.location
  resource_group_name = data.azurerm_resource_group.main.name
  os_type             = "Linux"
  ip_address_type     = "Public"
  dns_name_label      = "opsfabric-demoapp"
  restart_policy      = "Always"

  image_registry_credential {
    server   = azurerm_container_registry.main.login_server
    username = azurerm_container_registry.main.admin_username
    password = azurerm_container_registry.main.admin_password
  }

  container {
    name   = "demoapp"
    image  = "${azurerm_container_registry.main.login_server}/demoapp:latest"
    cpu    = "0.5"
    memory = "1.0"

    environment_variables = {
      APPLICATIONINSIGHTS_CONNECTION_STRING = azurerm_application_insights.main.connection_string
      APP_ENV                               = "demo"
    }

    ports {
      port     = 5000
      protocol = "TCP"
    }

    liveness_probe {
      http_get {
        path   = "/health"
        port   = 5000
        scheme = "Http"
      }
      initial_delay_seconds = 15
      period_seconds        = 30
    }
  }

  # Send container stdout/stderr to Log Analytics
  diagnostics {
    log_analytics {
      workspace_id  = azurerm_log_analytics_workspace.main.workspace_id
      workspace_key = azurerm_log_analytics_workspace.main.primary_shared_key
      log_type      = "ContainerInsights"
    }
  }

  tags = {
    project = "opsfabric-demo"
  }

  depends_on = [azurerm_container_registry.main]
}

# ---------------------------------------------------------------------------
# Action Group — fires webhook to OpsFabric when an alert triggers
# ---------------------------------------------------------------------------

resource "azurerm_monitor_action_group" "opsfabric" {
  name                = "opsfabric-alerts"
  resource_group_name = data.azurerm_resource_group.main.name
  short_name          = "opsfabric"

  webhook_receiver {
    name                    = "opsfabric-webhook"
    service_uri             = var.opsfabric_webhook_url
    use_common_alert_schema = true
  }

  tags = {
    project = "opsfabric-demo"
  }
}

# ---------------------------------------------------------------------------
# Alert Rule 1 — Application Exceptions (log alert)
# Fires when AppExceptions count > threshold in 5 minutes.
# Uses KQL against the Log Analytics workspace.
# ---------------------------------------------------------------------------

resource "azurerm_monitor_scheduled_query_rules_alert_v2" "exceptions" {
  name                = "demoapp-high-exceptions"
  resource_group_name = data.azurerm_resource_group.main.name
  location            = data.azurerm_resource_group.main.location
  description         = "Fires when the demo app logs more than ${var.error_alert_threshold} exceptions in 5 minutes"
  severity            = 2
  enabled             = true

  scopes                  = [azurerm_log_analytics_workspace.main.id]
  evaluation_frequency    = "PT5M"
  window_duration         = "PT5M"
  auto_mitigation_enabled = true

  criteria {
    query                   = <<-KQL
      AppExceptions
      | where AppRoleName == "demoapp"
      | summarize ExceptionCount = count()
    KQL
    time_aggregation_method = "Count"
    operator                = "GreaterThan"
    threshold               = var.error_alert_threshold

    failing_periods {
      minimum_failing_periods_to_trigger_alert = 1
      number_of_evaluation_periods             = 1
    }
  }

  action {
    action_groups = [azurerm_monitor_action_group.opsfabric.id]
  }

  tags = {
    project = "opsfabric-demo"
  }

  depends_on = [azurerm_application_insights.main]
}

# ---------------------------------------------------------------------------
# Alert Rule 2 — Container CPU (metric alert)
# Fires when container CPU millicores exceeds threshold.
# ---------------------------------------------------------------------------

resource "azurerm_monitor_metric_alert" "cpu" {
  name                = "demoapp-high-cpu"
  resource_group_name = data.azurerm_resource_group.main.name
  description         = "Fires when demoapp container CPU exceeds ${var.cpu_alert_threshold} millicores"
  severity            = 2
  frequency           = "PT1M"
  window_size         = "PT5M"
  auto_mitigate       = true

  scopes = [azurerm_container_group.app.id]

  criteria {
    metric_namespace = "Microsoft.ContainerInstance/containerGroups"
    metric_name      = "CpuUsage"
    aggregation      = "Average"
    operator         = "GreaterThan"
    threshold        = var.cpu_alert_threshold
  }

  action {
    action_group_id = azurerm_monitor_action_group.opsfabric.id
  }

  tags = {
    project = "opsfabric-demo"
  }
}
