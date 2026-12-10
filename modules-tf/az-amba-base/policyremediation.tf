data "azapi_resource" "policy_assignments" {
  for_each = module.amba.policy_assignment_resource_ids

  resource_id = each.value
  type        = "Microsoft.Authorization/policyAssignments@2026-07-01"

  response_export_values = {
    id                 = "id"
    name               = "name"
    displayName        = "properties.displayName",
    policyDefinitionId = "properties.policyDefinitionId",
    scope              = "properties.scope",
    type               = "type"
  }
}

output "zzz_policy_assignments" {
  value = data.azapi_resource.policy_assignments
}

# get individual policy list from policySets
data "azapi_resource" "policy_set_definitions" {
  for_each = module.amba.policy_assignment_resource_ids

  resource_id = data.azapi_resource.policy_assignments[each.key].output.policyDefinitionId
  # type could be either policySetDefinitions or policyDefinitions depending on the resource ID
  type = "${regexall("(?i)/providers/(Microsoft[.]Authorization/[^/]+)", data.azapi_resource.policy_assignments[each.key].output.policyDefinitionId)[0][0]}@2026-07-01"

  response_export_values = {
    id                = "id"
    name              = "name"
    displayName       = "properties.displayName"
    policyDefinitions = "properties.policyDefinitions[*].{definitionVersion: definitionVersion, policyDefinitionId: policyDefinitionId, policyDefinitionReferenceId: policyDefinitionReferenceId}"
  }
}

output "zzz_policy_set_definitions" {
  value = data.azapi_resource.policy_set_definitions
}

# data "azapi_resource" "policy_definitions" {
#   for_each = {
#     for member in flatten([
#       for assignment_key, policy_set in data.azapi_resource.policy_set_definitions : [
#         for definition in policy_set.output.policyDefinitions : {
#           assignment_key = assignment_key
#           reference_id   = definition.policyDefinitionReferenceId
#           resource_id    = definition.policyDefinitionId
#         }
#       ]
#     ]) : "${member.assignment_key}/${member.reference_id}" => member.resource_id
#   }

#   resource_id = each.value
#   type        = "Microsoft.Authorization/policyDefinitions@2026-07-01"

#   response_export_values = {
#     id          = "id"
#     name        = "name"
#     displayName = "properties.displayName"
#   }
# }

# output "zzz_policy_definitions" {
#   value = data.azapi_resource.policy_definitions
# }

resource "azapi_resource_action" "policy_remediation" {
  for_each = {
    for k, v in module.amba.policy_assignment_resource_ids : k => v
    if k == "iaih-d9-mg-ecpa-platform/Deploy-AMBA-VM"
  }

  type = "Microsoft.PolicyInsights/remediations@2024-10-01"
  resource_id = "${replace(
    data.azapi_resource.policy_assignments[each.key].id,
    "/(?i)/providers/Microsoft[.]Authorization/policyAssignments/([^/]+)$/",
    "/providers/Microsoft.PolicyInsights/remediations/$1"
  )}_${data.azapi_resource.policy_set_definitions[each.key].output.policyDefinitions[0].policyDefinitionReferenceId}"

  action = null # http request at resource
  method = "PUT"

  body = {
    properties = {
      policyAssignmentId          = data.azapi_resource.policy_assignments[each.key].id
      policyDefinitionReferenceId = data.azapi_resource.policy_set_definitions[each.key].output.policyDefinitions[0].policyDefinitionReferenceId
      failureThreshold = {
        percentage = 0 # 0 --> never fail
      }
      resourceDiscoveryMode = "ExistingNonCompliant" # "ReEvaluateCompliance": Evaluating compliance before remediation is only supported for remediations at subscription scope and below.
    }
  }

  response_export_values = ["*"]
}

# output "zzz_policy_remediation" {
#   value = azapi_resource_action.policy_remediation
# }
