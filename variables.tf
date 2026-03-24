variable "subscription_id" {
  description = "Azure subscription ID"
  type        = string
}

variable "tenant_id" {
  description = "Azure tenant ID"
  type        = string
}

variable "client_id" {
  description = "Azure service principal client ID"
  type        = string
}

variable "client_secret" {
  description = "Azure service principal client secret"
  type        = string
  sensitive   = true
}

variable "resource_group_name" {
  description = "Resource group name (already created)"
  type        = string
  default     = "opsfabric-demo"
}

variable "location" {
  description = "Azure region"
  type        = string
  default     = "eastus"
}

variable "acr_name" {
  description = "Azure Container Registry name (must be globally unique, alphanumeric only)"
  type        = string
  default     = "opsfabricdemo"
}

variable "opsfabric_webhook_url" {
  description = "OpsFabric webhook URL for Azure Monitor alerts"
  type        = string
  default     = "http://localhost:8888/opsfabric/webhooks/inbound/azure_monitor"
}

variable "error_alert_threshold" {
  description = "Number of exceptions in 5 minutes that triggers the error alert"
  type        = number
  default     = 3
}

variable "cpu_alert_threshold" {
  description = "CPU millicores threshold that triggers the CPU alert"
  type        = number
  default     = 400
}
