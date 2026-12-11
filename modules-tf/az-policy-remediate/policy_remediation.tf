# ------------------------ REMEDIATION -----------------------------
resource "terraform_data" "policy_assignment_change" {
  for_each = var.policy_assignments_with_thumbprints

  input = {
    id                           = each.value.id
    scope                        = each.value.scope
    policyDefinitionId           = each.value.policyDefinitionId
    policyDefinitionReferenceIds = each.value.policyDefinitionReferenceIds
  }

  triggers_replace = [
    each.value.id,
    each.value.scope,
    each.value.policyDefinitionId,
    each.value.parametersThumbprint,
    each.value.policyDefinitionThumbprint
  ]

  lifecycle {
    action_trigger {
      events = [
        after_create,
        after_update
      ]
      actions = [
        action.azapi_resource_action.policy_remediation
      ]
      condition  = strcontains(each.value.policyDefinitionId, "Microsoft.Authorization/policyDefinitions")
      on_failure = continue
    }

    action_trigger {
      events = [
        after_create,
        after_update
      ]
      actions = [
        action.azapi_resource_action.policy_set_remediation
      ]
      condition  = strcontains(each.value.policyDefinitionId, "Microsoft.Authorization/policySetDefinitions")
      on_failure = continue
    }
  }

  depends_on = [
    terraform_data.subscription_policy_assignment_change
  ]
}

# policy remediation for a plain policy assignment (not a policySet)
action "azapi_resource_action" "policy_remediation" {

  config {
    type = "Microsoft.PolicyInsights/remediations@2024-10-01"
    # construct a remediation task id freshly for every run
    resource_id = "/subscriptions/${caller.output.subscriptionId}/providers/Microsoft.PolicyInsights/remediations/${uuid()}"

    method = "POST"
    action = "triggerEvaluation"

    body = {
      properties = {
        policyAssignmentId          = caller.output.id
        policyDefinitionReferenceId = null
        failureThreshold = {
          percentage = 0 # 0 --> never fail
        }
        resourceDiscoveryMode = "ExistingNonCompliant" # "ReEvaluateCompliance": Evaluating compliance before remediation is only supported for remediations at subscription scope and below.
      }
    }
  }
}

# policy remediation must be run per policy within a policySet (policyDefinitionReferenceId)
action "azapi_resource_action" "policy_set_remediation" {
  for_each = toset(caller.output.policyDefinitionReferenceIds)

  config {
    type = "Microsoft.PolicyInsights/remediations@2024-10-01"
    # construct a remediation task id freshly for every run
    resource_id = "/subscriptions/${caller.output.subscriptionId}/providers/Microsoft.PolicyInsights/remediations/${each.key}_${uuid()}"

    method = "POST"
    action = "triggerEvaluation"

    body = {
      properties = {
        policyAssignmentId          = caller.output.id
        policyDefinitionReferenceId = each.key
        failureThreshold = {
          percentage = 0 # 0 --> never fail
        }
        resourceDiscoveryMode = "ExistingNonCompliant" # "ReEvaluateCompliance": Evaluating compliance before remediation is only supported for remediations at subscription scope and below.
      }
    }
  }
}
