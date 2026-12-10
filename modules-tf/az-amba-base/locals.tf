locals {

  amba_alz_resource_group_tags = merge(
    # remove ECP-created tags but add the generic _deployed_by_amba tag
    {
      for k, v in data.azapi_resource.rg.tags : k => v
      if !contains(["createdBy", "hidden-deployed_by_ecp"], k)
    },
    { "${var.amba_deployed_by_amba_tag_name}" = "true" } # add default tag so removal script can identify them
  )

  policy_assignments_to_modify = {
    "${var.amba_root_management_group_name}" = {
      policy_assignments = {
        Deploy-AMBA-Notification = {
          creation_enabled = false
          # not_scopes = []
          # parameters = {
          #   ALZAlertSeverity = jsonencode({ value = var.alert_severity })
          # }
        }
      }
    }
  }
}
