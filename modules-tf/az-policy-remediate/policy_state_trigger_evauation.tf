# --------------- POLICY STATE EVALUATION TRIGGER ------------

resource "terraform_data" "subscription_policy_state_evaluation" {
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
        after_create
      ]
      actions = [
        action.azapi_resource_action.subscription_policy_state_evaluation
      ]
      on_failure = continue
    }

    destroy = false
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

resource "time_sleep" "post_evaluation_cool_down" {
  for_each = var.subscription_policy_assignments_with_thumbprint

  create_duration = "120s"
  triggers = {
    # This sets up a proper dependency on the RAM association
    state_eval_id = terraform_data.subscription_policy_state_evaluation[each.key].id
  }
}
