output "id" {
  description = "The Azure Resource ID of the custom log table."
  value       = azurerm_log_analytics_workspace_table_custom_log.this.id
}

output "name" {
  description = "The table name, which is also the KQL table name every query and alert rule refers to. Force-new."
  value       = azurerm_log_analytics_workspace_table_custom_log.this.name
}

output "workspace_id" {
  description = "The Resource ID of the workspace containing the table. Force-new."
  value       = azurerm_log_analytics_workspace_table_custom_log.this.workspace_id
}

output "column_names" {
  description = "The names of the columns this module declares — the map keys, in sorted order."
  value       = sort(keys(var.columns))
}

output "column_types" {
  description = "The declared columns as a name-to-type map, which is the form a schema review reads most easily."
  value       = { for k, v in var.columns : k => v.type }
}

output "standard_column_names" {
  description = "The names of the standard columns the platform adds to every custom log table. Computed, so its value appears after apply — useful for confirming which columns you did not have to declare."
  value       = [for c in azurerm_log_analytics_workspace_table_custom_log.this.standard_column : c.name]
}

output "solutions" {
  description = "The Log Analytics solutions associated with this table, as reported by the service. Computed."
  value       = azurerm_log_analytics_workspace_table_custom_log.this.solutions
}

output "retention_in_days" {
  description = "The table's interactive retention, in days."
  value       = azurerm_log_analytics_workspace_table_custom_log.this.retention_in_days
}

output "total_retention_in_days" {
  description = "The table's total retention, in days — interactive retention plus the cheaper long-term tier."
  value       = azurerm_log_analytics_workspace_table_custom_log.this.total_retention_in_days
}

# Emitted so a review can find the capability decisions without reading every configuration.
output "uses_basic_plan" {
  description = "Derived. True when plan is \"Basic\", which reduces ingestion cost but rules the table out of scheduled alert rules and restricts its query surface. Changing a plan is limited to once a week, so this is worth asserting on."
  value       = var.plan == "Basic"
}

output "archives_beyond_interactive" {
  description = "Derived. True when total retention exceeds interactive retention, meaning data ages into the cheaper long-term tier rather than being dropped."
  value = (
    var.retention_in_days == null || var.total_retention_in_days == null
    ? false
    : var.total_retention_in_days > var.retention_in_days
  )
}
