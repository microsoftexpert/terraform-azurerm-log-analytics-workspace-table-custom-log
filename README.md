# ☁️ Azure **Log Analytics Custom Log Table** Terraform Module

> Creates a custom log (`_CL`) table in a Log Analytics workspace and owns its column schema, retention and plan (`azurerm_log_analytics_workspace_table_custom_log`). Targets `hashicorp/azurerm ~> 4.0`.

[![Terraform](https://img.shields.io/badge/Terraform-%3E%3D1.12.0-7B42BC?logo=terraform)](https://developer.hashicorp.com/terraform)
[![Provider](https://img.shields.io/badge/azurerm-~%3E%204.0-0078D4?logo=microsoftazure)](https://registry.terraform.io/providers/hashicorp/azurerm/latest)
[![Module](https://img.shields.io/badge/module-v1.0.0-1F6FEB)](https://github.com/microsoftexpert/terraform-azurerm-log-analytics-workspace-table-custom-log)
[![Type](https://img.shields.io/badge/type-standalone-8957E5)](https://github.com/microsoftexpert/terraform-azurerm-log-analytics-workspace-table-custom-log)
[![Resources](https://img.shields.io/badge/1%20resource%20%2F%202%20blocks-2E7D32)](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/log_analytics_workspace_table_custom_log)

## 🧩 Overview

- 🆕 **Creates** a `_CL` table in a Log Analytics workspace and declares its columns — for data the platform does not model: application events, an appliance's exports, anything arriving through a Data Collection Rule's custom stream.
- 🧬 Columns are a **keyed map**, so a duplicate column name is impossible to express and adding one never re-indexes the others.
- 📛 `name` **must end with `_CL`** — the service reserves that suffix. Checked at plan time.
- 💥 **A destroy here deletes the table and its data.** That is the sharp difference from `terraform-azurerm-log-analytics-workspace-table`, which only manages settings on a table it did not create.
- 💸 `plan` and the two retention fields are the cost levers, with three real constraints the module enforces at plan time.
- 🕰️ **Changing a table's `plan` is limited to once a week**, so a wrong plan choice cannot be iterated on.
- 🪣 The table on its own collects nothing — ingestion is a Data Collection Rule's job.

> 💡 **Why it matters:** This is the one table module in this family that brings a table into existence, which makes its destroy semantics and its column types the two decisions worth slowing down for. A column type is effectively permanent once rows are arriving, and a rename destroys the table — both of them string edits that look harmless in a diff.

## ❤️ Support this project

If this module saves you time, please consider supporting its continued development:

- ⭐ **Star** the repository on GitHub.
- 🤝 Connect on **LinkedIn**: [linkedin.com/in/microsoftexpert](https://linkedin.com/in/microsoftexpert)
- ☕ **Buy me a coffee**: [buymeacoffee.com/microsoftexpert](https://buymeacoffee.com/microsoftexpert)

---

## 🗺️ Where this fits in the family

```mermaid
flowchart LR
  rg["terraform-azurerm-resource-group"]
  ws["terraform-azurerm-log-analytics-workspace: the family keystone, also owns data-export rules and solutions"]
  cluster["terraform-azurerm-log-analytics-cluster: dedicated cluster for CMK and commitment-tier pricing"]
  cmk["terraform-azurerm-log-analytics-cluster-customer-managed-key: bind the key AFTER the identity is granted on the vault"]
  qp["terraform-azurerm-log-analytics-query-pack"]
  qpq["terraform-azurerm-log-analytics-query-pack-query: name is a GUID, display_name is the label"]
  ls["terraform-azurerm-log-analytics-linked-service: Automation Account OR Cluster, two unrelated links in one resource"]
  lsa["terraform-azurerm-log-analytics-linked-storage-account: redirect ONE data class, by Resource ID, NO keys"]
  si["terraform-azurerm-log-analytics-storage-insights: READ storage. REQUIRES a full-control account KEY."]
  ss["terraform-azurerm-log-analytics-saved-search: query or reusable FUNCTION. Every field force-new."]
  wt["terraform-azurerm-log-analytics-workspace-table: per-table retention and PLAN. The only one of the three with plan."]
  wtcl["terraform-azurerm-log-analytics-workspace-table-custom-log: CREATES a _CL table and owns its columns"]
  wtms["terraform-azurerm-log-analytics-workspace-table-microsoft: six Microsoft tables only. NO plan argument."]
  dwe["terraform-azurerm-log-analytics-datasource-windows-event: LEGACY agent path"]
  dwp["terraform-azurerm-log-analytics-datasource-windows-performance-counter: LEGACY agent path"]
  aa["terraform-azurerm-automation-account"]
  sa["terraform-azurerm-storage-account"]
  kv["terraform-azurerm-key-vault: soft delete AND purge protection REQUIRED"]
  dcr["terraform-azurerm-monitor-data-collection-rule: the MODERN replacement for both datasource modules, and how data reaches a _CL table"]
  ds["terraform-azurerm-monitor-diagnostic-setting: the KEYLESS alternative to storage-insights"]

  rg -->|"resource_group_name, location"| ws
  ws -->|"id, BY ID"| lsa
  ws -->|"id, BY ID"| si
  ws -->|"id as log_analytics_workspace_id"| ss
  ws -->|"id, BY ID"| wt
  ws -->|"id, BY ID"| wtcl
  ws -->|"id, BY ID"| wtms
  ws -->|"id, BY ID"| ls
  ws -->|"name plus resource_group_name, BY NAME"| dwe
  ws -->|"name plus resource_group_name, BY NAME"| dwp
  qp -->|"id, BY ID"| qpq
  aa -->|"id as read_access_id"| ls
  cluster -->|"id as write_access_id, workspace sku must be LACluster"| ls
  cluster -->|"id, plus identity_principal_id feeds the vault grant"| cmk
  kv -->|"key versionless_id, prefer unpinned"| cmk
  sa -->|"ids, no keys"| lsa
  sa -->|"id PLUS a full-control account key"| si
  dcr -->|"prefer this for anything new"| dwe
  dcr -->|"prefer this for anything new"| dwp
  dcr -->|"custom stream writes into the table"| wtcl
  ds -->|"prefer this to avoid the key"| si
  wt -->|"OVERLAP: both own retention on the same table. Pick ONE owner."| wtms

  classDef me fill:#0078D4,stroke:#004578,color:#fff;
  classDef keystone fill:#004578,stroke:#001f3f,color:#fff;
  classDef sib fill:#eef2f7,stroke:#b8c4d0,color:#1b1b1b;
  class ws keystone;
  class cluster,qp,ls,lsa,si,ss,wt,wtcl,wtms,cmk,qpq,dwe,dwp me;
  class rg,aa,sa,kv,dcr,ds sib;
```

## 🧬 What this module builds

```mermaid
flowchart TB
  peer["SHAPE NOTE: this is a workspace-anchored PEER of workspace-table and workspace-table-microsoft, not a child of either"]
  why["all three take workspace_id plus name, and NONE takes a table ID. A name-prefix reading suggests a parent-child link the schema does not support."]
  job["THIS one CREATES a table. The base module only changes settings on a table that already exists."]
  loss["so a destroy here DELETES the table and everything ingested into it, where a destroy on the base module only drops a settings override"]
  cl["name MUST end with _CL: the service reserves that suffix for custom log tables and rejects anything else. Checked at plan time."]
  rename["and name is force-new, so a rename destroys the old table. A string edit that loses data."]
  cols["columns are REQUIRED, at least one: the service will not create a table with no columns"]
  keyed["presented as a KEYED MAP rather than an ordered list, because KQL addresses columns by name. A duplicate becomes inexpressible and adding one never re-indexes the others."]
  types["column types are a closed case-sensitive set: boolean, dateTime, dynamic, guid, int, long, real, string. Note the capital T in dateTime."]
  perm["get them right BEFORE data arrives: retyping a column that already holds rows is not a Terraform-side operation"]
  std["the platform adds its OWN standard columns. Do not declare those. They come back as standard_column_names."]
  plan["plan is Analytics or Basic, and Basic is a CAPABILITY decision: Basic tables cannot back scheduled alert rules"]
  week["AND a plan change is limited to ONCE A WEEK, so a wrong choice cannot be iterated on"]
  ret["retention_in_days CANNOT be set when plan is Basic, and must be less than or equal to total_retention_in_days"]
  steps["total_retention_in_days above 730 accepts only discrete steps: 1095, 1460, 1826, 2191, 2556, 2922, 3288, 3653, 4018, 4383"]
  nodata["the table on its own collects NOTHING. Ingestion is a Data Collection Rule's job, with a custom stream whose output columns match this schema."]
  notags["no tags on this resource type"]
  this["terraform-azurerm-log-analytics-workspace-table-custom-log"]
  keystone["azurerm_log_analytics_workspace_table_custom_log.this"]

  peer -->|"read this first"| why
  why -->|"so"| job
  job -->|"consequence"| loss
  loss -->|"lifecycle"| this
  cl -->|"hard service rule"| rename
  rename -->|"force-new"| this
  cols -->|"required"| keyed
  keyed -->|"why a map"| types
  types -->|"case-sensitive"| perm
  perm -->|"schema"| this
  std -->|"do not redeclare"| this
  plan -->|"capability"| week
  week -->|"and slow to correct"| ret
  ret -->|"cross-field"| steps
  steps -->|"validated at plan"| this
  nodata -->|"prerequisite"| this
  notags -->|"tail"| this
  this -->|"creates"| keystone

  classDef me fill:#0078D4,stroke:#004578,color:#fff;
  classDef keystone fill:#004578,stroke:#001f3f,color:#fff;
  classDef sib fill:#eef2f7,stroke:#b8c4d0,color:#1b1b1b;
  class this me;
  class keystone keystone;
  class peer,why,job,loss,cl,rename,cols,keyed,types,perm,std,plan,week,ret,steps,nodata,notags sib;
```

**Resource inventory**

| Resource | Count | Notes |
|---|---|---|
| `azurerm_log_analytics_workspace_table_custom_log.this` | 1 | The keystone. `name` and `workspace_id` force-new. No tags on this type. |
| `column` blocks | 1..n | Rendered from a keyed map; at least one required. |

## ✅ Provider / Versions

| Requirement | Value |
|---|---|
| Terraform | `>= 1.12.0` |
| `hashicorp/azurerm` | `~> 4.0` |
| Provider block | **None in this module.** The caller configures `provider "azurerm"`, including the mandatory `features {}` block, and supplies authentication. |

**Schema notes that bite** — confirmed against the live provider schema and its documentation:

- **`name` must end with `_CL`.** The service reserves that suffix for custom log tables and rejects anything else.
- **`name` and `workspace_id` are force-new**, and this resource *creates* the table — so a rename or a move destroys the old table and everything in it.
- **At least one `column` is required.** The schema marks the block `min_items = 1`.
- **Column types are case-sensitive** and drawn from a closed set: `boolean`, `dateTime`, `dynamic`, `guid`, `int`, `long`, `real`, `string`. Note the capital `T` in `dateTime`.
- **`retention_in_days` cannot be set when `plan` is `"Basic"`** — Basic retention is fixed and service-controlled.
- **`retention_in_days` must be ≤ `total_retention_in_days`** — interactive retention is a subset of total retention.
- **`total_retention_in_days` above 730 accepts only discrete steps**: 1095, 1460, 1826, 2191, 2556, 2922, 3288, 3653, 4018, 4383.
- **Changing a table's `plan` is limited to once a week.**
- **`solutions` and `standard_column` are computed** — the platform's own columns come back rather than being declared.
- **The resource type supports no `tags`.**

## 🔑 Required Azure RBAC Roles / Permissions

| Scope | Role / permission | Why |
|---|---|---|
| The workspace | **Log Analytics Contributor**, or a custom role with `Microsoft.OperationalInsights/workspaces/tables/*` | The table is a child of the workspace. |

> ⚠️ Whoever can apply this configuration can also destroy the table, and with it everything ingested into it. Review a change to `name` or `workspace_id` the way you would review a data deletion, because that is what it is.

## Azure Prerequisites

- The **`Microsoft.OperationalInsights`** resource provider registered on the subscription.
- An existing Log Analytics workspace.
- **A settled column schema.** Types are effectively permanent once data is arriving — decide them before ingestion starts.
- A plan for how data will reach the table. The table on its own collects nothing.

## 📁 Module Structure

```
terraform-azurerm-log-analytics-workspace-table-custom-log/
├── providers.tf   # required_version + the pinned azurerm provider. No provider block.
├── variables.tf   # workspace_id, name, columns, plan, retention fields, metadata, timeouts
├── main.tf        # the keystone resource + column blocks from a keyed map
├── outputs.tf     # id, name, schema maps, standard columns, retention, derived flags
├── README.md      # this document
├── SCOPE.md       # the cross-module contract, including the peer shape note
├── LICENSE        # MIT
└── .gitignore
```

## ⚙️ Quick Start

```hcl
provider "azurerm" {
  features {}
}

module "app_events_table" {
  source = "git::https://github.com/microsoftexpert/terraform-azurerm-log-analytics-workspace-table-custom-log.git?ref=v1.0.0"

  workspace_id = module.law.id
  name         = "AppEvents_CL"

  columns = {
    "TimeStamp"  = { type = "dateTime" }
    "RequestId"  = { type = "string" }
    "DurationMs" = { type = "real" }
    "Succeeded"  = { type = "boolean" }
  }

  retention_in_days       = 30
  total_retention_in_days = 365
}
```

> ℹ️ The caller configures the provider, its authentication, and the mandatory `features {}` block. This module declares none of them.

> 💡 A short interactive window with a long total retention is the shape that keeps a chatty custom table affordable — see example 6.

## 🔌 Cross-Module Contract

**Consumes**

| Input | Type | Source module |
|---|---|---|
| `workspace_id` | `string` | `terraform-azurerm-log-analytics-workspace` → `id` |
| `name` | `string` | caller decision — must end `_CL` |
| `columns` | `map(object({...}))` | caller decision — the schema, keyed by column name |
| `plan` | `string` | caller decision — a capability decision as well as a cost one |
| `retention_in_days` / `total_retention_in_days` | `number` | caller decision |

**Emits**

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

## 📚 Example Library

Values these examples reference but do not create are declared inputs:

```hcl
variable "event_hub_id" {
  description = "event hub id of an existing resource these examples reference."
  type        = string
}

variable "storage_account_id" {
  description = "storage account id of an existing resource these examples reference."
  type        = string
}
```

The examples below reference existing resources by ID or name rather than creating them; this module owns only
its own resource. Those references are declared inputs:

```hcl
variable "qp_id" {
  description = "id of an existing qp that these examples reference but do not create."
  type        = string
}
```

<details><summary><strong>1 · This module creates a table; its sibling does not</strong></summary>

```hcl
# THIS module — brings a new table into existence and owns its schema.
module "app_events_table" {
  source       = "git::https://github.com/microsoftexpert/terraform-azurerm-log-analytics-workspace-table-custom-log.git?ref=v1.0.0"
  workspace_id = module.law.id
  name         = "AppEvents_CL"
  columns      = { "RequestId" = { type = "string" } }
}
```

```hcl
# The SIBLING module — changes settings on a table that already exists.
module "perf_retention" {
  source       = "git::https://github.com/microsoftexpert/terraform-azurerm-log-analytics-workspace-table.git?ref=v1.0.0"
  workspace_id = module.law.id
  name         = "Perf"
  plan         = "Analytics"
}
```

> ⚠️ **The destroy semantics are what separate them.** Removing the first module deletes `AppEvents_CL` and everything ingested into it. Removing the second returns `Perf` to the workspace's default settings and touches no data.

> ℹ️ All three table resources in this family take `workspace_id` plus `name` and none takes a table ID, so a name-prefix reading that makes one a child of another is wrong. They are peers covering different kinds of table.
</details>

<details><summary><strong>2 · The `_CL` suffix is a hard rule</strong></summary>

```hcl
name = "AppEvents_CL"   # ✅
```

```hcl
name = "AppEvents"      # ❌ rejected at plan
name = "AppEvents_cl"   # ❌ rejected at plan — case matters
name = "_CL"            # ❌ rejected at plan — suffix only
```

```text
Error: Invalid value for variable

  name must end with "_CL" — the service reserves that suffix for custom log
  tables and rejects any other name.
```

> 💡 The service enforces this itself, so the plan-time check does not add a rule — it moves the failure earlier, before the rest of the configuration has been planned around a name that was never going to work.

> ℹ️ The suffix is also why a `_CL` table is instantly recognisable in a query: `AppEvents_CL` is visibly not a platform table.
</details>

<details><summary><strong>3 · Renaming destroys the table</strong></summary>

```text
  # module.app_events_table.azurerm_log_analytics_workspace_table_custom_log.this
  # must be replaced
-/+ resource "azurerm_log_analytics_workspace_table_custom_log" "this" {
      ~ name = "AppEvents_CL" -> "ApplicationEvents_CL" # forces replacement
    }
```

> ⚠️ **This is a data-loss operation.** The old table is destroyed and a new empty one created. There is no rename, and no migration.

> 💡 The table name is also the KQL name every query, alert rule and workbook refers to, so it is worth choosing once and then leaving alone. `display_name` exists for a friendlier label and updates in place.

> ℹ️ `workspace_id` is force-new for the same reason and with the same consequence: a table does not move between workspaces.
</details>

<details><summary><strong>4 · Columns are a keyed map</strong></summary>

```hcl
columns = {
  "TimeStamp"  = { type = "dateTime" }
  "RequestId"  = { type = "string", description = "Correlation ID from the caller" }
  "DurationMs" = { type = "real", display_name = "Duration (ms)" }
  "Succeeded"  = { type = "boolean" }
  "Payload"    = { type = "dynamic" }
}
```

> 💡 The map key **is** the column name. That makes a duplicate impossible to express, keeps the rendered block order deterministic, and means adding a sixth column never disturbs the other five.

> ℹ️ KQL addresses columns by name rather than position, which is why a keyed map is the honest shape here and an ordered list would only invite a false sense that order matters.

> ⚠️ At least one column is required — the service will not create a table with no columns, and an empty map is rejected at plan.
</details>

<details><summary><strong>5 · Column types are case-sensitive, and effectively permanent</strong></summary>

```hcl
# ✅ The eight legal types.
{ type = "boolean" }  { type = "dateTime" } { type = "dynamic" } { type = "guid" }
{ type = "int" }      { type = "long" }     { type = "real" }    { type = "string" }
```

```hcl
# ❌ Rejected at plan.
{ type = "String" }    # wrong case
{ type = "datetime" }  # the capital T in dateTime is required
{ type = "float" }     # not a type here — use real
{ type = "bool" }      # not a type here — use boolean
```

> ⚠️ **Get these right before data arrives.** Retyping a column that already holds rows is not a Terraform-side operation, so the practical cost of a wrong type is a new column and a query that has to read both.

> 💡 The two worth pausing on: `int` versus `long` for anything that counts bytes or IDs, and `real` versus `int` for a duration or a rate. `dynamic` is the right choice for a nested JSON payload and the wrong choice for anything you will filter on.
</details>

<details><summary><strong>6 · Retention: the affordable shape</strong></summary>

```hcl
retention_in_days       = 30  # interactive — the expensive tier
total_retention_in_days = 365 # total, including the cheap long-term tier
```

> 💡 Total retention **includes** interactive retention rather than extending past it, so this keeps 30 days instantly queryable and the remaining 335 retrievable at a much lower rate. For a chatty custom table that difference is the whole cost story.

> ⚠️ `retention_in_days` must be ≤ `total_retention_in_days`, checked at plan time. Reading total as "and then a further year" is the mistake the check catches.

```hcl
# ❌ Rejected at plan.
retention_in_days       = 400
total_retention_in_days = 365
```

```text
Error: Invalid value for variable

  retention_in_days must be less than or equal to total_retention_in_days —
  interactive retention is a subset of total retention, not an addition to it.
```
</details>

<details><summary><strong>7 · Long-term retention accepts only discrete steps</strong></summary>

```hcl
total_retention_in_days = 730   # ✅ anything from 4 to 730 is fine
total_retention_in_days = 1095  # ✅ three years — a legal step
total_retention_in_days = 4383  # ✅ twelve years — the top step
```

```hcl
total_retention_in_days = 900   # ❌ rejected at plan — not a step
```

```text
Error: Invalid value for variable

  total_retention_in_days must be between 4 and 730, or one of the long-term
  steps: 1095, 1460, 1826, 2191, 2556, 2922, 3288, 3653, 4018, 4383.
```

> 💡 The steps are roughly annual, so a requirement expressed in years lands on one naturally: 1095 ≈ 3 years, 1826 ≈ 5, 3653 ≈ 10.

> ℹ️ A retention requirement that comes from a records-retention policy is worth confirming with whoever owns that policy rather than rounding to the nearest step. The steps are what the service accepts; they are not advice about what to keep.
</details>

<details><summary><strong>8 · `Basic` is a capability decision, not only a cost one</strong></summary>

```hcl
plan = "Basic"
# retention_in_days = 30   # ⚠️ must be omitted — rejected at plan when Basic
total_retention_in_days = 365
```

```text
Error: Invalid value for variable

  retention_in_days cannot be set when plan is "Basic" — Basic retention is
  fixed and controlled by the service. Leave it null.
```

> ⚠️ **Basic tables cannot back scheduled alert rules** and support a reduced query surface. Choosing Basic for a table something needs to alert on breaks that alerting, and nothing in the plan says so.

> ⚠️ **A plan change is limited to once a week.** If the first choice is wrong, the correction waits — which makes this the one field here worth getting right on the first apply rather than iterating on.

> 💡 Check what reads a table before choosing Basic. `uses_basic_plan` is emitted so a policy check can find every Basic table without reading each configuration.
</details>

<details><summary><strong>9 · The platform's own columns come back, they are not declared</strong></summary>

```hcl
output "did_not_have_to_declare" {
  value = module.app_events_table.standard_column_names
}
# => ["TimeGenerated", ...]
```

> ℹ️ The service adds its own standard columns to every custom log table and reports them as a computed attribute. Declaring one of them yourself is redundant at best.

> 💡 Reading this output after the first apply is the quickest way to see the table's real schema — your columns plus the platform's — rather than assuming it matches the map you wrote.
</details>

<details><summary><strong>10 · The table collects nothing on its own</strong></summary>

```hcl
module "app_events_table" {
  source       = "git::https://github.com/microsoftexpert/terraform-azurerm-log-analytics-workspace-table-custom-log.git?ref=v1.0.0"
  workspace_id = module.law.id
  name         = "AppEvents_CL"
  columns = {
    "TimeStamp"  = { type = "dateTime" }
    "RequestId"  = { type = "string" }
    "DurationMs" = { type = "real" }
  }
}

# The table is a destination. This is what fills it.
module "app_events_dcr" {
  source = "git::https://github.com/microsoftexpert/terraform-azurerm-monitor-data-collection-rule.git?ref=v1.0.0"

  # name, resource_group_name and location are REQUIRED by that module.
  name                = "dcr-app-events"
  resource_group_name = var.resource_group_name
  location            = var.location

  # What is collected. Without a data_sources block the rule applies cleanly and gathers nothing.
  data_sources = {
    log_file = {
      app_events = {
        streams       = ["Custom-AppEvents_CL"]
        file_patterns = ["/var/log/app/events-*.log"]
        format        = "text"
        settings = {
          record_start_timestamp_format = "ISO 8601"
        }
      }
    }
  }

  # Where it goes. The custom table lives in the WORKSPACE, so a log_analytics destination is
  # what makes this rule reach it - an event hub and a blob container never can. Note the
  # shape: log_analytics is a KEYED MAP whose key is the destination name, while event_hub
  # is a singular object carrying its own `name`.
  destinations = {
    log_analytics = {
      law-dest = {
        workspace_resource_id = module.law.id
      }
    }
    event_hub = { event_hub_id = var.event_hub_id, name = "stream-out" }
  }

  data_flow = [
    {
      streams      = ["Custom-AppEvents_CL"]
      destinations = ["law-dest"]
      output_stream = "Custom-AppEvents_CL"
      # The transformation's OUTPUT COLUMNS must match the table schema declared above.
      # column_types is emitted by this module so it can be written against the declared
      # schema rather than a copy of it.
      transform_kql = "source | extend TimeStamp = todatetime(RawTime) | project TimeStamp, RequestId, DurationMs"
    },
    {
      streams      = ["Custom-AppEvents_CL"]
      destinations = ["stream-out"]
    }
  ]
}
```

> ⚠️ A table with a correct schema and no ingestion path is an empty table, and nothing reports that as a problem.

> 💡 The link between the two is the transformation's output column names and types. `column_types` is emitted from this module precisely so the DCR's transformation can be written against the declared schema rather than a copy of it.
</details>

<details><summary><strong>11 · Several tables, keyed</strong></summary>

```hcl
locals {
  custom_tables = {
    "AppEvents_CL" = {
      columns = {
        "TimeStamp"  = { type = "dateTime" }
        "RequestId"  = { type = "string" }
        "DurationMs" = { type = "real" }
      }
      retention = 30
      total     = 365
    }
    "ApplianceSyslog_CL" = {
      columns = {
        "TimeStamp" = { type = "dateTime" }
        "Host"      = { type = "string" }
        "Message"   = { type = "string" }
      }
      retention = 30
      total     = 1095 # a three-year requirement
    }
  }
}

module "custom_tables" {
  source   = "git::https://github.com/microsoftexpert/terraform-azurerm-log-analytics-workspace-table-custom-log.git?ref=v1.0.0"
  for_each = local.custom_tables

  workspace_id = module.law.id
  name         = each.key

  columns                 = each.value.columns
  retention_in_days       = each.value.retention
  total_retention_in_days = each.value.total
}
```

> 💡 Keyed by the table name, which is the only stable key available — and it matters here, because `name` is force-new and re-indexing would destroy tables.

> ⚠️ Removing an entry from this map destroys that table. In a map of tables that is easy to do by accident; it is worth a second look on any plan that shows a destroy here.
</details>

<details><summary><strong>12 · What a review should assert</strong></summary>

```hcl
output "custom_table_posture" {
  value = {
    for k, m in module.custom_tables : k => {
      columns   = m.column_types
      basic     = m.uses_basic_plan             # true blocks scheduled alert rules
      archives  = m.archives_beyond_interactive # false means data is dropped, not archived
      retention = "${m.retention_in_days}/${m.total_retention_in_days}"
    }
  }
}
```

> 🔒 Two useful policy rules: `basic == true` requires a statement of what reads the table, and `archives == false` on a table with a retention requirement is a finding rather than a preference.

> 💡 `column_types` is emitted as a name-to-type map because that is the form a schema review reads most easily, and it is also what a DCR transformation has to match.

> ⚠️ Neither flag is inferable from the other, which is why both are emitted. One is a capability risk; the other is a compliance shape.
</details>

<details><summary><strong>13 · 🏗️ End-to-end composition</strong></summary>

```hcl
provider "azurerm" {
  features {}
}

module "rg" {
  source = "git::https://github.com/microsoftexpert/terraform-azurerm-resource-group.git?ref=v1.0.0"

  name     = "rg-observability-prod"
  location = "eastus"
}

module "law" {
  source = "git::https://github.com/microsoftexpert/terraform-azurerm-log-analytics-workspace.git?ref=v1.0.0"

  name                = "law-observability-prod"
  resource_group_name = module.rg.name
  location            = module.rg.location

  daily_quota_gb = 50
}

# 1 · The custom table — schema settled before anything ingests into it.
module "app_events_table" {
  source = "git::https://github.com/microsoftexpert/terraform-azurerm-log-analytics-workspace-table-custom-log.git?ref=v1.0.0"

  workspace_id = module.law.id
  name         = "AppEvents_CL"

  description  = "Application request events from the order service"
  display_name = "Application Events"

  columns = {
    "TimeStamp"  = { type = "dateTime" }
    "RequestId"  = { type = "string", description = "Correlation ID from the caller" }
    "DurationMs" = { type = "real", display_name = "Duration (ms)" }
    "Succeeded"  = { type = "boolean" }
    "Payload"    = { type = "dynamic", description = "Unstructured detail; not for filtering" }
  }

  # Interactive for a month, retrievable for a year.
  retention_in_days       = 30
  total_retention_in_days = 365
}

# 2 · The ingestion path. Without this the table stays empty.
module "app_events_dcr" {
  source = "git::https://github.com/microsoftexpert/terraform-azurerm-monitor-data-collection-rule.git?ref=v1.0.0"

  # name, resource_group_name and location are REQUIRED by that module.
  name                = "dcr-app-events"
  resource_group_name = var.resource_group_name
  location            = var.location

  # What is collected. Without a data_sources block the rule applies cleanly and gathers nothing.
  data_sources = {
    log_file = {
      app_events = {
        streams       = ["Custom-AppEvents_CL"]
        file_patterns = ["/var/log/app/events-*.log"]
        format        = "text"
        settings = {
          record_start_timestamp_format = "ISO 8601"
        }
      }
    }
  }

  # Where it goes. The custom table lives in the WORKSPACE, so a log_analytics destination is
  # what makes this rule reach it - an event hub and a blob container never can. Note the
  # shape: log_analytics is a KEYED MAP whose key is the destination name, while event_hub
  # is a singular object carrying its own `name`.
  destinations = {
    log_analytics = {
      law-dest = {
        workspace_resource_id = module.law.id
      }
    }
    event_hub = { event_hub_id = var.event_hub_id, name = "stream-out" }
  }

  data_flow = [
    {
      streams      = ["Custom-AppEvents_CL"]
      destinations = ["law-dest"]
      output_stream = "Custom-AppEvents_CL"
      # The transformation's OUTPUT COLUMNS must match the table schema declared above.
      # column_types is emitted by this module so it can be written against the declared
      # schema rather than a copy of it.
      transform_kql = "source | extend TimeStamp = todatetime(RawTime) | project TimeStamp, RequestId, DurationMs"
    },
    {
      streams      = ["Custom-AppEvents_CL"]
      destinations = ["stream-out"]
    }
  ]
}

# 3 · A saved query so the table is usable by someone who did not build it.
module "slow_requests_query" {
  source = "git::https://github.com/microsoftexpert/terraform-azurerm-log-analytics-query-pack-query.git?ref=v1.0.0"

  query_pack_id = var.qp_id
  display_name  = "Order service — requests slower than 2s"

  body = <<-KQL
    AppEvents_CL
    | where DurationMs > 2000
    | summarize Slow = count() by bin(TimeStamp, 15m)
  KQL

  categories     = ["applications"]
  resource_types = ["microsoft.operationalinsights/workspaces"]
}

output "custom_table" {
  value = {
    kql_name   = module.app_events_table.name
    schema     = module.app_events_table.column_types
    platform   = module.app_events_table.standard_column_names
    basic      = module.app_events_table.uses_basic_plan             # expect false
    archives   = module.app_events_table.archives_beyond_interactive # expect true
  }
}
```

> 🔒 What the composition gets right: the schema is settled before ingestion exists, the plan stays `Analytics` so alert rules can read the table, data ages into the cheap tier rather than being dropped, and the workspace carries a `daily_quota_gb` as a backstop.

> ⚠️ What no plan will tell you: whether the DCR's transformation actually emits the column names and types declared in step 1. A mismatch drops rows rather than failing — which is why `column_types` is emitted for the transformation to be written against.

> 💡 Step 3 is the difference between a table and a table anyone uses. `AppEvents_CL` in a shared query pack is discoverable; the same query in someone's browser tab is not.
</details>

## 📥 Inputs

| Input | Type | Default | Notes |
|---|---|---|---|
| `workspace_id` | `string` | — | **Required.** Force-new. By Resource ID. |
| `name` | `string` | — | **Required.** Force-new. Must end `_CL`, validated. |
| `columns` | `map(object({...}))` | — | **Required**, non-empty. Keyed by column name; type validated. |
| `plan` | `string` | `null` | `Analytics` / `Basic`. Not validated — see below. |
| `retention_in_days` | `number` | `null` | 4–730. ⚠️ Rejected when `plan = "Basic"`. |
| `total_retention_in_days` | `number` | `null` | 4–730 or a long-term step. Carries the ≤ check. |
| `description` | `string` | `null` | Free text. |
| `display_name` | `string` | `null` | Cosmetic; KQL uses `name`. |
| `timeouts` | `object(...)` | `null` | `create` / `read` / `update` / `delete`. |

<details><summary><strong>Full schemas</strong></summary>

```hcl
variable "columns" {
  type = map(object({
    type         = string
    description  = optional(string)
    display_name = optional(string)
  }))
  # Keyed by column name: a duplicate is inexpressible, and adding one never re-indexes the others.
  # Validated: non-empty, and every type in {boolean, dateTime, dynamic, guid, int, long, real, string}.
  # ⚠️ Types are effectively permanent once rows are arriving. Do NOT declare the platform's standard
  #    columns — they come back as standard_column_names.
}

variable "plan" {
  type    = string
  default = null
  # Analytics (full query and alerting) or Basic (cheaper ingestion, restricted querying, fixed retention).
  # ⚠️ Basic is a CAPABILITY decision — Basic tables cannot back scheduled alert rules.
  # ⚠️ A plan change is limited to once a week.
  # Deliberately NOT validated against an enum, matching this suite's other table module: the set of plans
  # is a service concern that has changed over time, so a hard-coded list would reject a valid future value.
}

variable "retention_in_days" {
  type    = number
  default = null
  # Range 4-730. Cross-field checks are split so no two variables reference each other:
  # this one reads `plan`, and `total_retention_in_days` reads this one.
  validation {
    condition     = var.plan == "Basic" ? var.retention_in_days == null : true
    error_message = "retention_in_days cannot be set when plan is \"Basic\" — ..."
  }
}
```
</details>

## 🧾 Outputs

| Output | Description | Sensitive |
|---|---|---|
| `id` | The table's Resource ID. | no |
| `name` | The table name, which is also the KQL table name. | no |
| `workspace_id` | The containing workspace. | no |
| `column_names` | Declared column names, sorted. | no |
| `column_types` | Declared columns as a name-to-type map. | no |
| `standard_column_names` | The platform's own columns. Computed. | no |
| `solutions` | Solutions associated with the table. Computed. | no |
| `retention_in_days` | Interactive retention. | no |
| `total_retention_in_days` | Total retention. | no |
| `uses_basic_plan` | Derived — blocks scheduled alert rules when true. | no |
| `archives_beyond_interactive` | Derived — data ages into the cheap tier when true. | no |

> 🔒 Nothing sensitive is accepted or emitted. This module carries a table definition only.

## 🧠 Architecture Notes

- **The peer relationship is stated as a design fact rather than left implicit.** `azurerm_log_analytics_workspace_table`, `..._custom_log` and `..._microsoft` share a name prefix, and a reader could reasonably expect the latter two to be children of the first. They are not: all three take `workspace_id` plus `name` and none takes a table ID. The three are peers covering different kinds of table.

- **The destroy difference is the most consequential thing about this module.** Its sibling's destroy drops a settings override; this one's deletes a table and its contents. Both look like the same kind of resource in a plan, so the distinction is worth stating rather than leaving to be discovered.

- **Columns are a keyed map because KQL addresses columns by name.** The key makes a duplicate inexpressible, keeps rendered block order deterministic, and means adding a column never re-indexes the others — which matters more than usual given how much of this resource is force-new.

- **The `_CL` check moves a service rule earlier rather than adding one.** The service enforces the suffix; validating it at plan time means the failure arrives before the rest of the configuration has been planned around a name that could never work.

- **`plan` is a closed set and the provider validates it**, matching the settings-only sibling. The schema carries a case-sensitive `StringInSlice` over the service's plan enum, so an unrecognised value is refused offline before any Azure call. The description names the values and carries both consequences: the alerting restriction and the once-a-week change limit.

- **The cross-field checks are split to avoid a validation cycle.** `retention_in_days` reads `plan`; `total_retention_in_days` reads `retention_in_days`. Terraform rejects validations that reference each other, so the direction is deliberate.

- **The long-term retention steps are validated as the discrete set the service documents**, not as a range. A value like 900 is inside the numeric bounds and still rejected by the service, so accepting it at plan time would only defer the failure.

- **Standard columns are reported, not modelled.** The platform owns them, so the module's job is to tell the caller what they did not have to declare.

- **`column_types` exists for the ingestion side.** A Data Collection Rule's transformation has to emit exactly these names and types, and a mismatch drops rows silently — so the schema is emitted in the form that transformation needs.

- **No `tags`.** Tag the workspace instead.

## 🧱 Design Principles

| Concern | Secure default (empty call) | Opt-out (caller must type it) |
|---|---|---|
| Table naming | the `_CL` service rule enforced at plan time | — |
| Empty schema | a table with no columns rejected at plan | — |
| Column typing | closed, case-sensitive type set enforced | — |
| Duplicate columns | made inexpressible by the keyed map | — |
| Retention relationship | `retention ≤ total` enforced at plan time | — |
| Basic-plan conflict | `retention_in_days` with `Basic` rejected at plan | — |
| Capability visibility | `uses_basic_plan` emitted for policy assertion | — |
| Compliance visibility | `archives_beyond_interactive` emitted | — |
| Destroy semantics | stated plainly as data loss, not implied | — |
| Secrets | none accepted, none emitted | — |

- Before the first apply: settle the column types. They are effectively permanent once rows arrive.
- Before choosing `Basic`: know what queries and alert rules read the table, and that the correction waits a week.
- Before a rename: understand it destroys the table. Use `display_name` for a friendlier label instead.
- Before declaring the table done: confirm something actually ingests into it.

## 🚀 Runbook

```bash
terraform init -backend=false
terraform validate
terraform fmt -check
```

- Pin the source to a tag — `?ref=v1.0.0` — never a branch.
- Plan-only from here. A human applies from CI.
- ⚠️ **Read every plan that shows a replacement or a destroy on this resource as a data-loss plan**, because it is one.
- ⚠️ After apply, confirm rows are arriving and that their columns match the declared schema. A transformation mismatch drops rows without failing.
- ℹ️ Adding a column, editing retention, and changing `description`/`display_name` are all in-place updates.
- ℹ️ A `plan` change can only be made once a week — plan accordingly, in both senses.

## 🧪 Testing

`terraform validate` and `terraform fmt -check` are the offline gate. They confirm:

- `workspace_id`, `name` and `columns` are present and typed correctly;
- `name` ends with `_CL` and is more than the suffix alone;
- `columns` is non-empty and every type is one of the eight legal values;
- `retention_in_days` is within 4–730 and absent when `plan = "Basic"`;
- `total_retention_in_days` is within range or a documented long-term step, and is not less than `retention_in_days`;
- the `timeouts` value is an object of Go duration strings - but note that a key the type does not declare is SILENTLY DISCARDED rather than refused, so a misspelling here produces no error anywhere and the provider default quietly applies;
- the module declares no `provider` block.

What only `plan` and `apply` exercise:

- whether the workspace exists;
- whether the table name is already taken in that workspace;
- whether a `plan` change is inside the once-a-week window.

What **no** Terraform command checks at any stage:

- **whether anything ingests into the table.** An empty table with a correct schema looks identical to a working one;
- **whether a Data Collection Rule's transformation emits these exact column names and types.** A mismatch drops rows;
- whether the retention chosen satisfies a records-retention requirement. That is a question for whoever owns the policy.

## 💬 Example Output

```text
Outputs:

archives_beyond_interactive = true
column_names                = ["DurationMs", "Payload", "RequestId", "Succeeded", "TimeStamp"]
column_types                = {
  "DurationMs" = "real"
  "Payload"    = "dynamic"
  "RequestId"  = "string"
  "Succeeded"  = "boolean"
  "TimeStamp"  = "dateTime"
}
id                          = "/subscriptions/00000000-.../workspaces/law-observability-prod/tables/AppEvents_CL"
name                        = "AppEvents_CL"
retention_in_days           = 30
solutions                   = ["LogManagement"]
standard_column_names       = ["TimeGenerated"]
total_retention_in_days     = 365
uses_basic_plan             = false
workspace_id                = "/subscriptions/00000000-.../workspaces/law-observability-prod"
```

> 💡 `uses_basic_plan = false` with `archives_beyond_interactive = true` is the shape to expect for a table something alerts on. Either one flipping should have a recorded reason.

## 🔍 Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| Plan rejects the name | It does not end with `_CL`, or is the suffix alone. | Add the suffix, with that exact case (example 2). |
| Plan rejects a column type | Wrong case, or a type from another system. | Use one of the eight legal values (example 5). |
| Plan rejects an empty `columns` | The service will not create a table with no columns. | Declare at least one (example 4). |
| Plan rejects `retention_in_days` | `plan` is `Basic`, where retention is service-controlled. | Omit it (example 8). |
| Plan rejects `total_retention_in_days` | A value above 730 that is not a documented step. | Use a step (example 7). |
| Plan rejects the retention pair | `retention_in_days` exceeds `total_retention_in_days`. | Total includes interactive, not adds to it (example 6). |
| A small edit shows a replacement | `name` or `workspace_id` changed — both force-new. | ⚠️ This destroys the table and its data (example 3). |
| The table exists but is empty | Nothing ingests into it. | Add a Data Collection Rule (example 10). |
| Rows arrive but a column is always empty | The transformation emits a different column name or type. | Match `column_types` exactly (example 10). |
| A scheduled alert rule cannot use the table | The table is on the `Basic` plan. | Move it to `Analytics` — but the change waits a week (example 8). |
| A plan change is rejected outright | A plan change was made within the last week. | Wait. There is no override (example 8). |
| A column you expected is missing from `column_names` | It is a platform standard column, not one you declared. | Check `standard_column_names` (example 9). |
| Apply fails saying the table already exists | The name is taken in that workspace. | Choose another, or import the existing table. |

## 🔗 Related Docs

- [`azurerm_log_analytics_workspace_table_custom_log`](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/log_analytics_workspace_table_custom_log) — provider documentation for this resource.
- [`azurerm_log_analytics_workspace_table`](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/log_analytics_workspace_table) — the settings-only peer, and the only one of the three that carries `plan`.
- [`azurerm_monitor_data_collection_rule`](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/monitor_data_collection_rule) — how data reaches a custom table.
- [Log Analytics table plans](https://learn.microsoft.com/azure/azure-monitor/logs/data-platform-logs) — what `Analytics` and `Basic` mean.
- [Configure data retention](https://learn.microsoft.com/azure/azure-monitor/logs/data-retention-configure) — interactive versus total retention.
- Sibling modules in this family: `terraform-azurerm-log-analytics-workspace`, `terraform-azurerm-log-analytics-workspace-table`, `terraform-azurerm-log-analytics-workspace-table-microsoft`.
- This module's [`SCOPE.md`](./SCOPE.md).

> 💙 *"Infrastructure as Code should be standardized, consistent, and secure."*
