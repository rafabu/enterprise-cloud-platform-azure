locals {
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
