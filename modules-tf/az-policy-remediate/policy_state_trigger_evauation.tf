# --------------- POLICY STATE EVALUATION TRIGGER ------------

resource "terraform_data" "subscription_policy_assignment_change" {
  for_each = var.subscription_policy_assignments_with_thumbprint

  input = {
    subscriptionId              = each.value.subscriptionId
    policyAssignmentsThumbprint = each.value.policyAssignmentsThumbprint
  }

  triggers_replace = [
    each.value.subscriptionId,
    each.value.policyAssignmentsThumbprint
  ]

  lifecycle {
    action_trigger {
      events = [
        after_create,
        after_update
      ]
      actions = [
        action.azapi_resource_action.subscription_policy_state_evaluation
      ]
      on_failure = continue
    }
  }
}

# terraform is waiting until the resource returns 200
#     immediately after calling there will be a 202 (Accepted) but
#     in our case this is great as the terraform module will wait until
#     the evaluation is complete and returns 200.
#     expect roughly 15-30 minutes.
action "azapi_resource_action" "subscription_policy_state_evaluation" {
  config {
    type        = "Microsoft.PolicyInsights/policyStates@2024-10-01"
    resource_id = "/subscriptions/${caller.output.subscriptionId}/providers/Microsoft.PolicyInsights/policyStates/latest"

    method = "POST"
    action = "triggerEvaluation"

    body = {}
  }
}


# resource "azapi_resource_action" "policy_remediation" {
#   for_each = {
#     for k, v in module.amba.policy_assignment_resource_ids : k => v
#     if k == "iaih-d9-mg-ecpa-platform/Deploy-AMBA-VM"
#   }

#   type = "Microsoft.PolicyInsights/remediations@2024-10-01"
#   resource_id = "${replace(
#     data.azapi_resource.policy_assignments[each.key].id,
#     "/(?i)/providers/Microsoft[.]Authorization/policyAssignments/([^/]+)$/",
#     "/providers/Microsoft.PolicyInsights/remediations/$1"
#   )}_${data.azapi_resource.policy_definitions[each.key].output.policyDefinitions[0].policyDefinitionReferenceId}"

#   action = null # http request at resource
#   method = "PUT"

#   body = {
#     properties = {
#       policyAssignmentId          = data.azapi_resource.policy_assignments[each.key].id
#       policyDefinitionReferenceId = data.azapi_resource.policy_definitions[each.key].output.policyDefinitions[0].policyDefinitionReferenceId
#       failureThreshold = {
#         percentage = 0 # 0 --> never fail
#       }
#       resourceDiscoveryMode = "ExistingNonCompliant" # "ReEvaluateCompliance": Evaluating compliance before remediation is only supported for remediations at subscription scope and below.
#     }
#   }

#   response_export_values = ["*"]
# }

# output "zzz_policy_remediation" {
#   value = azapi_resource_action.policy_remediation
# }
