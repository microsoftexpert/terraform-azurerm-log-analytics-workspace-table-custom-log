# SCOPE — `terraform-azurerm-log-analytics-workspace-table-custom-log`

## Design intent

Creates a **custom log table** (`_CL`) in a Log Analytics workspace and owns its column schema, retention and plan. The
keystone `azurerm_log_analytics_workspace_table_custom_log` is named `this`.

This is the module that brings a table into existence for data the platform does not model — application events, an
appliance's exports, anything arriving through a Data Collection Rule's custom stream. Its sibling
`terraform-azurerm-log-analytics-workspace-table` manages settings on tables that already exist; this one defines a new
table and the shape of what goes into it.

## Shape note

This module owns **exactly one resource**, and it is a workspace-anchored **peer** of
`terraform-azurerm-log-analytics-workspace-table` and `terraform-azurerm-log-analytics-workspace-table-microsoft`, not a
child of either. All three take `workspace_id` plus `name` and none takes a table ID; they differ in which kind of table
they address and what they can change. A name-prefix reading suggests a parent-child relationship that the schema does
not support.

## In scope

- `azurerm_log_analytics_workspace_table_custom_log` — a single keystone resource named `this`, including its `column`
  blocks rendered from a keyed map.

## Out of scope / consumed by id

- The Log Analytics workspace — owned by `terraform-azurerm-log-analytics-workspace`, consumed by `id`.
- **Ingestion into the table.** This module defines the table and its schema; getting data into it is a Data Collection
  Rule's job — `terraform-azurerm-monitor-data-collection-rule`, with a custom stream and a transformation whose output
  columns match the schema declared here.
- **The platform's standard columns.** The service adds them and this module emits them back as
  `standard_column_names`; they are not declared here.
- Microsoft-defined tables and settings-only changes to existing tables — the peer resource types in the shape note.
- Alert rules, saved searches and query pack queries that read the table — separate resources.
- Diagnostic settings and RBAC — compose `terraform-azurerm-monitor-diagnostic-setting` and
  `terraform-azurerm-role-assignments` against the workspace.

## Consumes

| Input | Type | Source module |
|---|---|---|
| `workspace_id` | `string` | `terraform-azurerm-log-analytics-workspace` → `id` |
| `name` | `string` | caller decision — must end `_CL` |
| `columns` | `map(object({...}))` | caller decision — the table's schema, keyed by column name |
| `plan` | `string` | caller decision — a capability decision as well as a cost one |
| `retention_in_days` / `total_retention_in_days` | `number` | caller decision |

## 🔑 Required Azure RBAC Roles / Permissions

| Scope | Role / permission | Why |
|---|---|---|
| The workspace | **Log Analytics Contributor**, or a custom role with `Microsoft.OperationalInsights/workspaces/tables/*` | The table is a child of the workspace. |

## Azure Prerequisites

- The **`Microsoft.OperationalInsights`** resource provider registered on the subscription.
- An existing Log Analytics workspace.
- **A settled column schema.** Column types are effectively permanent once data is arriving, so decide them before
  ingestion starts rather than after.
- A plan for how data will reach the table — the table on its own collects nothing.

## Emits

| Output | Description | Consumed by |
|---|---|---|
| `id` | The table's Resource ID. | imports, policy checks |
| `name` | The table name, which is also the KQL table name. Force-new. | queries, alert rules, workbooks |
| `workspace_id` | The containing workspace. Force-new. | review |
| `column_names` / `column_types` | The declared schema. | schema review, DCR transformation authoring |
| `standard_column_names` | The platform's own columns. Computed. | review |
| `solutions` | Solutions associated with the table. Computed. | review |
| `retention_in_days` / `total_retention_in_days` | The retention settings. | cost and compliance review |
| `uses_basic_plan` | Derived — `true` means scheduled alert rules cannot use the table. | policy checks |
| `archives_beyond_interactive` | Derived — `true` when data ages into the cheaper tier. | compliance review |

## Provider gotchas

- **`name` must end with `_CL`.** The service reserves that suffix for custom log tables and rejects anything else.
  Checked at plan time here.
- **`name` and `workspace_id` are force-new**, and this resource *creates* the table — so a rename or a move destroys the
  old table and everything ingested into it. That distinguishes it sharply from the settings-only sibling, where a
  destroy leaves the table alone.
- **At least one `column` is required.** The service will not create a table with no columns.
- **Column types are case-sensitive** and drawn from a closed set: `boolean`, `dateTime`, `dynamic`, `guid`, `int`,
  `long`, `real`, `string`. Note the capital `T` in `dateTime`.
- **`retention_in_days` cannot be set when `plan` is `Basic`** — Basic retention is fixed and service-controlled.
- **`retention_in_days` must be less than or equal to `total_retention_in_days`** — interactive retention is a subset of
  total retention, not an addition to it.
- **`total_retention_in_days` above 730 accepts only discrete steps**: 1095, 1460, 1826, 2191, 2556, 2922, 3288, 3653,
  4018, 4383. Arbitrary values in that range are rejected.
- **Changing a table's `plan` is limited to once a week**, so a wrong plan choice cannot simply be iterated on.
- **`Basic` is a capability change, not only a cost change.** Basic tables cannot back scheduled alert rules and support a
  reduced query surface.
- **The resource type supports no `tags`.**

## Design decisions

- **Columns are a keyed map rather than an ordered list.** A table's columns are addressed by name in KQL, so the key is
  the column name: a duplicate becomes impossible to express, adding a column never re-indexes the others, and the
  rendered block order is deterministic. This follows this suite's rule that collections are keyed maps, never `count`.
- **The `_CL` suffix is validated at plan time**, because it is a hard service rule that is trivially checkable and
  otherwise surfaces as an apply-time rejection after everything else has already been planned.
- **`name` length is checked beyond the suffix**, so `"_CL"` alone is rejected rather than accepted as a table name.
- **`plan` is a closed set and the provider validates it**, matching the settings-only sibling: the schema carries a
  case-sensitive `StringInSlice` over the service's plan enum, so an unrecognised value is refused offline. The
  description names the values and states both the capability consequence and the once-a-week change limit.
- **The cross-field checks are split so no two variables reference each other** — `retention_in_days` reads `plan`, and
  `total_retention_in_days` reads `retention_in_days`. Terraform rejects validations that reference each other, so the
  direction is deliberate rather than incidental.
- **The destroy-is-data-loss difference from the sibling module is documented explicitly.** Both modules look alike from
  their names; one destroy removes a settings override, the other removes a table and its contents.
- **Standard columns are emitted rather than modelled.** The platform owns them, so the module's job is to report what
  the caller did not have to declare, not to reproduce it.
- Per this module suite's single-primary-resource convention, the keystone resource is named `this`. All argument,
  force-new and value-set facts are confirmed against the live provider schema and its documentation.
