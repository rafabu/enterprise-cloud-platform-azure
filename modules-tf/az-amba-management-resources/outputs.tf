output "resource_group_name" {
  value = module.amba_management.resource_group_name
}

output "resource_group_id" {
  value = provider::azapi::subscription_resource_id(data.azapi_client_config.mgmt.subscription_id, "Microsoft.Resources/resourceGroups", [data.azurecaf_name.rg.result])
}

output "user_assigned_managed_identity_name" {
  value = module.amba_management.user_assigned_managed_identity_name
}

output "user_assigned_managed_identity_id" {
   value = provider::azapi::resource_group_resource_id(data.azapi_client_config.mgmt.subscription_id, data.azurecaf_name.rg.result, "Microsoft.ManagedIdentity/userAssignedIdentities", [data.azurecaf_name.id.result])
}
