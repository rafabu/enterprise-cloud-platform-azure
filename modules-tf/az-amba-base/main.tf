data "azapi_resource" "rg" {
  type        = "Microsoft.Resources/resourceGroups@2025-04-01"
  resource_id = var.amba_resource_group_id

  response_export_values = ["*"]
}

module "alz" {
  source  = "Azure/avm-ptn-alz/azurerm"
  version = var.avm-ptn-alz_version

  architecture_name = "ecp-${var.ecp_deployment_alz_library}-v1"
  location          = var.azure_location

  parent_resource_id = var.ecp_azure_root_parent_management_group_id

  # amba UAMI is created in upstream terraform module; no extra dependency needed
  policy_assignments_dependencies = []

  # policy_assignments_to_modify = {
  #   (local.root_management_group_name) = {
  #     policy_assignments = {
  #       Deploy-AMBA-Notification = {
  #         parameters = {
  #           ALZAlertSeverity = jsonencode({ value = var.alert_severity })
  #         }
  #       }
  #     }
  #   }
  # }


  policy_default_values = {
    amba_alz_management_subscription_id            = jsonencode({ value = provider::azapi::parse_resource_id("Microsoft.ManagedIdentity/userAssignedIdentities", var.amba_user_assigned_managed_identity_id).subscription_id })
    amba_alz_resource_group_location               = jsonencode({ value = data.azapi_resource.rg.location })
    amba_alz_resource_group_name                   = jsonencode({ value = data.azapi_resource.rg.name })
    amba_alz_resource_group_tags                   = jsonencode({ value = data.azapi_resource.rg.tags })
    amba_alz_user_assigned_managed_identity_name   = jsonencode({ value = provider::azapi::parse_resource_id("Microsoft.ManagedIdentity/userAssignedIdentities", var.amba_user_assigned_managed_identity_id).name })
    amba_alz_byo_user_assigned_managed_identity_id = jsonencode({ value = var.amba_user_assigned_managed_identity_id })

    # amba_alz_disable_tag_name                      = jsonencode({ value = var.amba_disable_tag_name })
    # amba_alz_disable_tag_values                    = jsonencode({ value = var.amba_disable_tag_values })
    # amba_alz_action_group_email                    = jsonencode({ value = var.action_group_email })
    # amba_alz_arm_role_id                           = jsonencode({ value = var.action_group_arm_role_id })
    # amba_alz_webhook_service_uri                   = jsonencode({ value = var.webhook_service_uri })
    # amba_alz_event_hub_resource_id                 = jsonencode({ value = var.event_hub_resource_id })
    # amba_alz_function_resource_id                  = jsonencode({ value = var.function_resource_id })
    # amba_alz_function_trigger_url                  = jsonencode({ value = var.function_trigger_uri })
    # amba_alz_logicapp_resource_id                  = jsonencode({ value = var.logic_app_resource_id })
    # amba_alz_logicapp_callback_url                 = jsonencode({ value = var.logic_app_callback_url })
    # amba_alz_byo_alert_processing_rule             = jsonencode({ value = var.bring_your_own_alert_processing_rule_resource_id })
    # amba_alz_byo_action_group                      = jsonencode({ value = var.bring_your_own_action_group_resource_id })
    # amba_alz_sha_action_group_resources = jsonencode({
    #   value = {
    #     actionGroupEmail    = var.action_group_email
    #     logicappResourceId  = var.logic_app_resource_id
    #     logicappCallbackUrl = var.logic_app_callback_url
    #     eventHubResourceId  = var.event_hub_resource_id
    #     webhookServiceUri   = var.webhook_service_uri
    #     functionResourceId  = var.function_resource_id
    #     functionTriggerUrl  = var.function_trigger_uri
    #   }
    # })
  }

  enable_telemetry                     = false
  role_assignment_name_use_random_uuid = true

  # acts as a depends_on workaround, specific to this AVM module
  # dependencies = {
  #   policy_role_assignments = [
  #   ]
  # }
}
