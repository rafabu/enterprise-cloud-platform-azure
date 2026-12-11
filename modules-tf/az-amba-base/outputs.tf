output "amba_policy_assignment_resource_ids" {
  value = module.amba.policy_assignment_resource_ids
}

output "amba_policy_definition_resource_ids" {
  value = module.amba.policy_definition_resource_ids
}

output "amba_policy_set_definition_resource_ids" {
  value = module.amba.policy_set_definition_resource_ids
}

output "amba_policy_assignment_thumbprints" {
  value = local.amba_policy_assignments_with_thumbprints
}

output "amba_policy_assignment_subscription_thumbprints" {
  value = local.amba_subscription_policy_assignments
}
