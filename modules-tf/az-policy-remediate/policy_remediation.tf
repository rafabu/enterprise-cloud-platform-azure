# ------------------------ REMEDIATION -----------------------------
locals {
  policy_assignment_policy_definition_reference_id_list = [
    for k, v in var.policy_assignments_with_thumbprints : {
      for r in v.policyDefinitionReferenceIds : "${k}/${r}" => {
        id                          = v.id
        scope                       = v.scope
        policyDefinitionId          = v.policyDefinitionId
        policyDefinitionReferenceId = r
        parametersThumbprint        = v.parametersThumbprint
        policyDefinitionThumbprint  = v.policyDefinitionThumbprint
      }
    }
  ]

  policy_assignment_policy_definition_reference_ids = zipmap(
    flatten([for entry, attr in local.policy_assignment_policy_definition_reference_id_list : keys(attr)]),
    flatten([for entry, attr in local.policy_assignment_policy_definition_reference_id_list : values(attr)])
  )
}

resource "terraform_data" "policy_remediation" {
  for_each = local.policy_assignment_policy_definition_reference_ids

  input = {
    id                          = each.value.id
    scope                       = each.value.scope
    policyDefinitionId          = each.value.policyDefinitionId
    policyDefinitionReferenceId = each.value.policyDefinitionReferenceId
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
        after_create
      ]
      actions = [
        action.azapi_resource_action.policy_remediation
      ]
      on_failure = continue
    }

    destroy = false
  }

  depends_on = [
    terraform_data.subscription_policy_state_evaluation,
    time_sleep.post_evaluation_cool_down
  ]
}

# policy remediation for a plain policy assignment or a poliySet
action "azapi_resource_action" "policy_remediation" {
  config {
    type = "Microsoft.PolicyInsights/remediations@2024-10-01"
    # construct a remediation task id freshly for every run by using a UUID
    resource_id = "${caller.output.scope}/providers/Microsoft.PolicyInsights/remediations/${uuid()}"

    method = "PUT"
    action = null # http request at resource

    body = {
      properties = {
        policyAssignmentId          = caller.output.id
        policyDefinitionReferenceId = try(caller.output.policyDefinitionReferenceId, null)
        failureThreshold = {
          percentage = 0 # 0 --> 0% are allowd to fail without notification
        }
        resourceDiscoveryMode = "ExistingNonCompliant" # "ReEvaluateCompliance": Evaluating compliance before remediation is only supported for remediations at subscription scope and below.
      }
    }
  }
}
