# ---------------------------------------------------------------------------------------------------------------------
# Primary identity
#
# Creates a custom log table in a Log Analytics workspace and declares its column schema.
#
# This is a workspace-anchored **peer** of `terraform-azurerm-log-analytics-workspace-table`, not a child of it. All
# of the table resources in this family take `workspace_id` plus `name` and none takes a table ID: the base resource
# manages retention and plan on a table that already exists, while this one *creates* a `_CL` table and owns its
# columns. They are different jobs against the same anchor.
# ---------------------------------------------------------------------------------------------------------------------

variable "workspace_id" {
  description = <<-EOT
    The Log Analytics workspace this table is created in. Required and FORCE-NEW.

    Take it from the `terraform-azurerm-log-analytics-workspace` module's `id` output. **This is the ARM
    Resource ID, not the workspace GUID** that several Log Analytics APIs and agent configurations call
    the "workspace ID" or "customer ID" - the two are unrelated strings and the GUID is refused here. The
    pattern is anchored to `Microsoft.OperationalInsights/workspaces` at both ends, so a resource group
    ID or a table ID is rejected rather than accepted as a near relative.

    FORCE-NEW, and on this resource that means something stronger than usual: **this module CREATES the
    table**, so replacing it destroys the table and everything in it. A `_CL` table cannot be moved
    between workspaces by editing this argument.
  EOT
  type        = string
  validation {
    condition     = can(regex("^/subscriptions/[^/]+/resourceGroups/[^/]+/providers/Microsoft[.]OperationalInsights/workspaces/[^/]+$", var.workspace_id))
    error_message = "workspace_id must be a full Log Analytics workspace Resource ID of the form /subscriptions/<sub>/resourceGroups/<rg>/providers/Microsoft.OperationalInsights/workspaces/<name>. The pattern is anchored to that exact type. Note this is the ARM Resource ID, NOT the workspace GUID that some Log Analytics APIs call the workspace or customer ID."
  }
}

variable "name" {
  description = <<-EOT
    The table's name. Required and FORCE-NEW.

    **IT MUST END IN `_CL`** - the provider's regex is `_CL$`, genuinely anchored at the end, and this
    module mirrors it with `endswith`. That suffix is how Azure marks a custom log table, and it is part
    of the KQL name: a table created as `AppEvents_CL` is queried as `AppEvents_CL`, suffix included.

    Note the family asymmetry. The sibling `-microsoft` resource has a similar-looking rule for custom
    COLUMNS - they must carry `_CF` - but its regex is **unanchored**, so containment is enough there
    while a suffix is required here. Reading one and assuming the other would be wrong in both
    directions.

    FORCE-NEW: **this module creates the table, so a rename destroys it and everything it holds.** There
    is no rename operation for a Log Analytics table; the data does not move to the new name. Decide the
    name once, and remember that any data collection rule, saved search, workbook or alert that
    references the old name breaks silently when the table underneath it is replaced.
  EOT
  type        = string

  validation {
    condition     = endswith(var.name, "_CL")
    error_message = "name must end with \"_CL\" — the service reserves that suffix for custom log tables and rejects any other name."
  }

  validation {
    condition     = length(var.name) > 3
    error_message = "name must be more than just the \"_CL\" suffix."
  }
}

# ---------------------------------------------------------------------------------------------------------------------
# The column schema
#
# Keyed by column name rather than presented as an ordered list: a table's columns are addressed by name in KQL, the
# key makes a duplicate column name impossible to express, and adding a column never disturbs the others.
#
# The platform adds its own standard columns (and exports them as `standard_column`) — do not declare those here.
# ---------------------------------------------------------------------------------------------------------------------

variable "columns" {
  description = <<-EOT
    The table's columns, keyed by column name. **At least one is required** — the service will not create a table with
    no columns.

    ```hcl
    columns = {
      "RequestId"   = { type = "string" }
      "DurationMs"  = { type = "real", display_name = "Duration (ms)" }
      "Succeeded"   = { type = "boolean", description = "Whether the request completed" }
    }
    ```

    Per column:
      type         = (required) one of "boolean", "dateTime", "dynamic", "guid", "int", "long", "real", "string"
      description  = (optional) free text
      display_name = (optional) the label shown in the portal; the KQL name is always the map key

    The map key is the column name, so a duplicate is impossible to express and adding a column never re-indexes the
    others.

    Column types are effectively permanent in practice: widening a type is not a Terraform-side operation, and
    removing or retyping a column that already holds data is a schema change against ingested rows. Get the types right
    before data starts arriving, particularly the difference between `int`/`long` and `real`.

    Do not declare the platform's own standard columns (`TimeGenerated` and friends). The service adds them and this
    module emits them back as `standard_column_names`.
  EOT
  type = map(object({
    type         = string
    description  = optional(string)
    display_name = optional(string)
  }))

  validation {
    condition     = length(var.columns) > 0
    error_message = "columns must contain at least one column — the service will not create a table with no columns."
  }

  validation {
    condition = alltrue([
      for c in var.columns : contains(["boolean", "dateTime", "dynamic", "guid", "int", "long", "real", "string"], c.type)
    ])
    error_message = "Each column type must be one of: boolean, dateTime, dynamic, guid, int, long, real, string (case-sensitive — note the capital T in dateTime)."
  }
  validation {
    condition     = alltrue([for k, c in var.columns : length(k) > 0 && k == trimspace(k)])
    error_message = "Each column name must be non-empty and carry no leading or trailing whitespace - the key is sent to Azure exactly as written."
  }
}

# ---------------------------------------------------------------------------------------------------------------------
# Plan and retention
#
# The cross-field checks are split so that no two variables reference each other: `retention_in_days` reads `plan`, and
# `total_retention_in_days` reads `retention_in_days`. Terraform rejects validations that reference each other, so this
# ordering is deliberate rather than incidental.
# ---------------------------------------------------------------------------------------------------------------------

variable "plan" {
  description = <<-EOT
    The table plan. Defaults to null, which leaves the service's own default (`Analytics`) in place.

    The values in use are `Analytics` (full query and alerting) and `Basic` (cheaper ingestion, restricted querying, and
    a fixed short interactive retention the service controls).

    **`Basic` is a capability decision, not only a cost one.** Basic tables cannot be used by scheduled alert rules
    and support a reduced query surface, so choosing it for a table that something needs to alert on breaks that
    alerting.

    **Changing a table's plan is limited to once a week.** A plan change is therefore not something to iterate on —
    if the first attempt is wrong, the correction waits.

    Deliberately **not** validated against an enum, matching this suite's other table module: the set of plans is a
    service concern that has changed over time, so a hard-coded list here would reject a valid future value. A wrong
    value fails at apply.
  EOT
  type        = string
  default     = null
  validation {
    condition     = var.plan == null ? true : contains(["Analytics", "Basic"], var.plan)
    error_message = "plan must be Analytics or Basic, case-sensitive. Those are the only two members of the provider's value set. Basic is cheaper to ingest and cannot be used with scheduled alert rules, and it refuses retention_in_days entirely on this resource."
  }
}

variable "retention_in_days" {
  description = <<-EOT
    Interactive retention for this table, in days - how long the data stays fully queryable and
    alertable. Optional; omitting it inherits the workspace default.

    The provider accepts 4 to 730 inclusive, as a whole number.

    **IT CANNOT BE SET AT ALL WHEN `plan` IS `Basic`.** The provider refuses any value in that
    combination, and note this is STRICTER than the base `log-analytics-workspace-table` resource, whose
    equivalent rule permits the specific value 30 and refuses only other values. Same conceptual
    constraint, two different implementations in one family - each module mirrors its own resource, which
    is why these two modules deliberately disagree.

    **INTERACTIVE RETENTION IS A SUBSET OF TOTAL RETENTION, NOT AN ADDITION TO IT.** A table with 30
    interactive days and 730 total days keeps data queryable for 30 days and then holds it in the cheaper
    long-term tier for the remaining 700 - not for 760.
  EOT
  type        = number
  default     = null

  validation {
    condition     = var.retention_in_days == null ? true : var.retention_in_days >= 4 && var.retention_in_days <= 730
    error_message = "retention_in_days must be between 4 and 730."
  }

  validation {
    condition     = var.plan == "Basic" ? var.retention_in_days == null : true
    error_message = "retention_in_days cannot be set when plan is \"Basic\" — Basic retention is fixed and controlled by the service. Leave it null."
  }
  validation {
    condition     = var.retention_in_days == null ? true : var.retention_in_days == floor(var.retention_in_days)
    error_message = "retention_in_days must be a whole number of days. The provider's argument is an integer and refuses a fractional value rather than rounding it."
  }
}

variable "total_retention_in_days" {
  description = <<-EOT
    Total retention for this table, in days — interactive retention plus the cheaper long-term tier. Defaults to null,
    which inherits the workspace default.

    Legal values are 4 to 730, or one of the long-term steps: 1095, 1460, 1826, 2191, 2556, 2922, 3288, 3653, 4018,
    4383. Values between 730 and 4383 that are not one of those steps are rejected.

    Total retention **includes** interactive retention rather than extending past it, so
    `retention_in_days <= total_retention_in_days` always holds. That check lives here.

    This is the lever for keeping a chatty custom table affordable: a short interactive window with a long total
    retention costs far less than a long interactive window.
  EOT
  type        = number
  default     = null

  validation {
    condition = (
      var.total_retention_in_days == null
      ? true
      : (
        (var.total_retention_in_days >= 4 && var.total_retention_in_days <= 730)
        || contains([1095, 1460, 1826, 2191, 2556, 2922, 3288, 3653, 4018, 4383], var.total_retention_in_days)
      )
    )
    error_message = "total_retention_in_days must be between 4 and 730, or one of the long-term steps: 1095, 1460, 1826, 2191, 2556, 2922, 3288, 3653, 4018, 4383."
  }

  validation {
    condition = (
      var.retention_in_days == null || var.total_retention_in_days == null
      ? true
      : var.retention_in_days <= var.total_retention_in_days
    )
    error_message = "retention_in_days must be less than or equal to total_retention_in_days — interactive retention is a subset of total retention, not an addition to it."
  }
  validation {
    condition     = var.total_retention_in_days == null ? true : var.total_retention_in_days == floor(var.total_retention_in_days)
    error_message = "total_retention_in_days must be a whole number of days. The provider's argument is an integer and refuses a fractional value rather than rounding it."
  }
}

# ---------------------------------------------------------------------------------------------------------------------
# Table metadata
# ---------------------------------------------------------------------------------------------------------------------

variable "description" {
  description = <<-EOT
    Free-text description of the table, shown in the portal's table browser. Optional.

    The provider requires it to be non-empty WHEN SET - a blank string is refused rather than treated as
    absent - so omit the argument instead of passing "".

    Worth writing here more than on most resources. A `_CL` table's columns are whatever you declared,
    its data arrives from a data collection rule defined somewhere else entirely, and nothing in the
    portal explains what any of it is for. This field is the only description a query author will find.
  EOT
  type        = string
  default     = null
  validation {
    condition     = var.description == null ? true : length(trimspace(var.description)) > 0
    error_message = "description, when set, must not be empty. The provider requires a non-empty string, so omit the argument rather than passing a blank one."
  }
}

variable "display_name" {
  description = <<-EOT
    Friendly name for the table in the portal. Optional; the table's real name is unchanged.

    The provider requires it to be non-empty when set, so omit the argument rather than passing "".

    **IT DOES NOT CHANGE THE KQL NAME.** Queries still reference the table by `name`, `_CL` suffix
    included, and a display name that hides the suffix is a trap for whoever writes the next query -
    they will type the friendly name and get an unknown-table error. Keep it recognisably related to the
    real name.
  EOT
  type        = string
  default     = null
  validation {
    condition     = var.display_name == null ? true : length(trimspace(var.display_name)) > 0
    error_message = "display_name, when set, must not be empty. The provider requires a non-empty string, so omit the argument rather than passing a blank one."
  }
}

# ---------------------------------------------------------------------------------------------------------------------
# Universal tail — this resource type supports no tags
# ---------------------------------------------------------------------------------------------------------------------

variable "timeouts" {
  description = <<-EOT
    Optional create/read/update/delete timeouts, for example "30m". All four operations exist on this
    resource.

    Creating a `_CL` table is a metadata operation and is normally quick. The slow case is a table with
    many columns, and the failure case worth knowing is not a timeout at all: a column change that the
    service considers incompatible is refused rather than applied slowly.

    Raising `read` helps more often than raising `create`, because it also bounds every refresh of a
    workspace that may hold hundreds of tables.

    OBJECT-TYPE CONVERSION SILENTLY DISCARDS A KEY THIS OBJECT DOES NOT DECLARE. A misspelled key is
    accepted, vanishes, and is reported by nothing - not validate, not plan.
  EOT
  type = object({
    create = optional(string)
    read   = optional(string)
    update = optional(string)
    delete = optional(string)
  })
  default = null
  validation {
    condition = var.timeouts == null ? true : alltrue([
      for t in [var.timeouts.create, var.timeouts.read, var.timeouts.update, var.timeouts.delete] :
      t == null ? true : can(regex("^[0-9]+(ns|us|ms|s|m|h)$", t))
    ])
    error_message = "each timeouts value must be a Go duration such as 30m, 90s or 1h. A bare number is not accepted, and neither is a form with a space."
  }
}
