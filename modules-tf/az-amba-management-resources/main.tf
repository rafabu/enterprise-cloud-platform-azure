
data "azapi_client_config" "mgmt" {
  provider = azapi.management
}

# AMBA ALZ resources module
module "amba_management" {
  source  = "Azure/avm-ptn-monitoring-amba-alz/azurerm"
  version = var.avm-ptn-monitoring-amba-alz_version

  providers = {
    azurerm = azurerm.management
    azapi   = azapi.management
  }

  location                   = var.azure_location
  root_management_group_name = var.alz_parent_management_group_resource_name

  resource_group_name                 = data.azurecaf_name.rg.result
  user_assigned_managed_identity_name = data.azurecaf_name.id.result

  enable_telemetry = false

  tags = var.azure_tags
}
