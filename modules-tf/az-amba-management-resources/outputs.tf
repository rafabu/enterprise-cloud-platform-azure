output "resource_group_name" {
  value = module.amba_management.resource_group_name
}

output "resource_group_id" {
  value = module.amba_management.resource_id
}

output "user_assigned_managed_identity_name" {
  value = module.amba_management.user_assigned_managed_identity_name
}

output "user_assigned_managed_identity_id" {
  value = module.amba_management.user_assigned_managed_identity_resource_id
}
