output "alz_management_group_resource_ids" {
  value = module.alz.management_group_resource_ids
}

# output "alz_policy_assignment_identity_ids" {
#     value = module.alz.policy_assignment_identity_ids
# }

output "alz_policy_assignment_resource_ids" {
  value = module.alz.policy_assignment_resource_ids
}

output "alz_policy_definition_resource_ids" {
  value = module.alz.policy_definition_resource_ids
}

# output "alz_policy_role_assignment_resource_ids" {
#     value = module.alz.policy_role_assignment_resource_ids
# }

output "alz_policy_set_definition_resource_ids" {
  value = module.alz.policy_set_definition_resource_ids
}

output "alz_role_definition_resource_ids" {
  value = module.alz.role_definition_resource_ids
}

output "alz_policy_assignment_thumbprints" {
  value = local.alz_policy_assignments_with_thumbprints
}

output "alz_policy_assignment_subscription_thumbprints" {
  value = local.alz_subscription_policy_assignments
}
