resource "azurerm_log_analytics_workspace_table_custom_log" "this" {
  workspace_id = var.workspace_id
  name         = var.name

  description  = var.description
  display_name = var.display_name

  plan                    = var.plan
  retention_in_days       = var.retention_in_days
  total_retention_in_days = var.total_retention_in_days

  # Keyed by column name, so the block order is deterministic and a duplicate name cannot be expressed.
  dynamic "column" {
    for_each = var.columns

    content {
      name         = column.key
      type         = column.value.type
      description  = try(column.value.description, null)
      display_name = try(column.value.display_name, null)
    }
  }

  dynamic "timeouts" {
    for_each = var.timeouts == null ? [] : [var.timeouts]

    content {
      create = try(timeouts.value.create, null)
      read   = try(timeouts.value.read, null)
      update = try(timeouts.value.update, null)
      delete = try(timeouts.value.delete, null)
    }
  }
}
