# Share Setup

## Module Overview

Share Setup is a PowerShell module that builds and maintains a configuration-driven file-share model for program folders. It supports AD group provisioning, SMB share setup, NTFS ACL management, reporting, and ACL rollback artifacts.

Core capabilities:

- Config-driven provisioning for root and program folders
- AD group creation and wiring (Read/Modify/Users/Owner, plus advanced-role groups)
- Optional SMB share creation/update with ABE support
- Idempotent ACL management with AddOnly or Enforce behavior
- Validation-only command for config checking before changes
- Detailed and summary ACL reports
- Snapshot-based ACL restore workflow

Exported commands:

- `New-ShareGroup`: Group provisioning and group wiring only
- `Invoke-ShareSetup`: Share, folder, and ACL orchestration
- `Test-ShareConfiguration`: Config validation only
- `Get-ShareAclReport`: Read-only ACL reporting
- `Restore-ShareSetupAcl`: ACL restore from prior run artifacts

## Quick Start

1. Import the module.

```powershell
cd D:\git-repo\DH\MiscScripts\ShareSetup
Import-Module .\ShareSetup\ShareSetup.psd1 -Force
```

1. Pick a config template and edit it.

- `ShareSetup/config/ShareSetup.Basic.config.psd1`
- `ShareSetup/config/ShareSetup.Advanced.config.psd1`

1. Validate configuration only.

```powershell
Test-ShareConfiguration -ConfigPath .\ShareSetup\config\ShareSetup.Advanced.config.psd1
```

1. Create/verify AD groups first.

```powershell
New-ShareGroup -ConfigPath .\ShareSetup\config\ShareSetup.Advanced.config.psd1 -WhatIf -Tee
New-ShareGroup -ConfigPath .\ShareSetup\config\ShareSetup.Advanced.config.psd1 -CreateAdminFullGroup -Tee
```

1. Preview share and ACL operations, then apply.

```powershell
Invoke-ShareSetup -ConfigPath .\ShareSetup\config\ShareSetup.Advanced.config.psd1 -WhatIf -Tee
Invoke-ShareSetup -ConfigPath .\ShareSetup\config\ShareSetup.Advanced.config.psd1 -Tee
```

1. Generate a post-run ACL report.

```powershell
Get-ShareAclReport -ConfigPath .\ShareSetup\config\ShareSetup.Advanced.config.psd1 -OutputFormat Both -Tee
```

## Examples

This section shows two common ways teams adopt the module, using the included config templates as starting points.

### Example 1: Two Programs with Program-Only Access

Team situation:

- Your company has two programs: Sunrise and Sunset.
- These programs need their files restricted to only individuals assigned to each program.
- You want a clean, repeatable baseline without subfolder-level policy yet.

Use this template:

- `ShareSetup/config/ShareSetup.Basic.config.psd1`

How teams usually adapt it:

1. Set `Settings.RootPath`, `Settings.ShareName`, and `Settings.DomainNetBIOSName`.
2. Confirm `Settings.AdminFullGroupName` points to your existing admin group.
3. Add your program entries under `Programs`.
4. Keep `PermissionSettings.Mode = 'AddOnly'` for initial rollout.
5. Run validation and `-WhatIf` first, then apply.

What this gives you:

- Predictable per-program groups (`Read`, `Modify`, `Users`, `Owner`)
- Program folder ACL consistency
- Low-risk first deployment path

Folder access intent in this Basic story:

- `RootPath` (the share root): Broadly accessible for discovery/traversal (for example Domain Users), so users can reach program folders without exposing every file listing when ABE is enabled.
- `Sunrise` folder: Accessible to Sunrise-assigned users through Sunrise program groups; not intended for Sunset users.
- `Sunset` folder: Accessible to Sunset-assigned users through Sunset program groups; not intended for Sunrise users.
- Why this model works: It separates programs cleanly with minimal policy complexity, so teams can standardize quickly before adding subfolder-level controls.

### Example 2: Sunrise Grows into Granular Access Control

Team situation:

- The Sunrise program has increased in size and now needs more granular access controls.
- Some Sunrise folders should remain broadly accessible to Sunrise users, while others need tighter access.
- Contractors and contractor companies need scoped access without giving blanket access to the whole program folder.

Use this template:

- `ShareSetup/config/ShareSetup.Advanced.config.psd1`

How teams usually adapt it:

1. Start with the same base settings as Basic mode.
2. For each program, declare `ContractorCompanies` your org actually uses.
3. Define each subfolder in `Subfolders` with `Sensitive` and `Access` rules.
4. Use role references first (`Role:Users`, `Role:Contractors`, `Role:ContractorCompany:<Company>`), then add explicit principals only where needed.
5. Validate config before each change set so invalid references are caught early.

What this gives you:

- Explicit subfolder ownership and access intent in config
- Repeatable handling for contractor-company access patterns
- Better long-term maintainability than one-off ACL edits

Sunrise folder policy in the included Advanced template:

- `Common`: Broadly accessible to Sunrise users (Read + Modify). Good for shared working documents where everyone on Sunrise collaborates.
- `Deliverables`: Sunrise users can Read + Modify; contractors can Read only. This supports contractor visibility while keeping final edits with internal program staff.
- `Finance`: Tighter controls (`Sensitive = $true`). Read is limited to `MYDOMAIN\Program Managers`; Modify is limited to `MYDOMAIN\Finance Team`. Contractors have no defined access.
- `Software Developers`: Sunrise users can Read; `Company02` contractors can Modify. Useful when one contractor company owns day-to-day updates in that workstream.
- `Hardware Developers`: Sunrise users can Read; `Company01` contractors can Modify. Mirrors software pattern but scoped to a different contractor company.
- `QA`: Broadly accessible to Sunrise users (Read + Modify). Appropriate when QA artifacts are maintained by the core Sunrise team.

Contractor access summary in this example:

- `Role:Contractors` has Read-only access in `Deliverables`.
- `Role:ContractorCompany:Company02` has Modify access in `Software Developers`.
- `Role:ContractorCompany:Company01` has Modify access in `Hardware Developers`.
- No contractor access is defined for `Finance` in this template.

### Adapting These Templates to Your Environment

Checklist:

1. Copy the closest template and rename it for your environment.
2. Replace example domain values and group names with real values.
3. Keep naming templates stable once in production to avoid group sprawl.
4. Use `Test-ShareConfiguration` and `-WhatIf` before every rollout.
5. Switch from `AddOnly` to enforce behavior only after report review and stakeholder sign-off.

## Detailed Reference

### Prerequisites

- Windows PowerShell 5.1 or later on a server/member server
- RSAT/feature availability for required modules
- `ActiveDirectory` module for AD operations
- `SmbShare` module for SMB share operations
- Required privileges:
- Create or modify AD groups when `CreateGroups = $true`
- Create or update SMB share settings when share operations are enabled
- Modify NTFS ACLs on the configured root and child folders

### Command Sequence and Separation of Duties

Recommended operational order:

1. `Test-ShareConfiguration`
2. `New-ShareGroup`
3. `Invoke-ShareSetup`
4. `Get-ShareAclReport`

`New-ShareGroup` and `Invoke-ShareSetup` are intentionally separated so AD administration and file-server administration can be performed by different teams.

### Configuration Model

Edit one of the templates in `ShareSetup/config`.

Required top-level settings:

- `Settings.ConfigurationType`: `Basic` or `Advanced`
- `Settings.RootPath`: Root folder path
- `Settings.ShareName`: SMB share name
- `Settings.DomainNetBIOSName`: Domain short name used for `DOMAIN\Group`
- `Settings.AdminFullGroupName`: Required admin group for full-control ACLs

Permission behavior:

- `Settings.PermissionSettings.Mode = AddOnly`: Adds required managed ACLs only
- `Settings.PermissionSettings.Mode = Enforce`: Removes unmanaged explicit Allow rules in scope
- `-RemoveUnmanagedPermissions` on `Invoke-ShareSetup` forces enforce behavior at runtime

### Basic vs Advanced

`Basic` mode:

- Manages root and per-program folders
- Applies managed Read/Modify model at program folder level

`Advanced` mode adds:

- `Programs[].Subfolders[]` support (single-level subfolders)
- `Programs[].ContractorCompanies[]` support
- Role-based subfolder access references and traversal ACLs
- Sensitive subfolder behavior with inheritance break (`Sensitive = $true`)

### Advanced Access Reference Syntax

Supported tokens in `Programs[].Subfolders[].Access`:

- `Role:Users`
- `Role:Owner`
- `Role:Contractors`
- `Role:ContractorCompany:<CompanyName>`
- Explicit principal strings like `MYDOMAIN\Program Managers`

Validation and runtime behavior:

- Invalid role tokens fail validation
- Unknown `Role:ContractorCompany:<CompanyName>` values fail validation
- Unresolvable advanced subfolder ACL principals are logged with context and skipped for ACL add
- Core required identities (for example admin group resolution in setup) still fail fast

### Group Model

Per program, templates generate and/or validate:

- `ACL_<Program>_Read`
- `ACL_<Program>_Modify`
- `<Program> Users`
- `<Program> Owner`

Wiring behavior:

- `<Program> Users` is nested into `ACL_<Program>_Modify`
- `<Program> Owner` is set as `ManagedBy` on Read/Modify/Users
- Membership update right is granted on `<Program> Users` for `<Program> Owner`

Advanced group scaffolding additionally includes:

- `<Program> Contractors`
- `<Program> Contractors - <Company>` per contractor company
- `ACL_<Program>_<Subfolder>_Read`
- `ACL_<Program>_<Subfolder>_Modify`
- `ACL_<Program>_<Subfolder>_Traverse`

### Runtime Switches

`Invoke-ShareSetup`:

- `-RemoveUnmanagedPermissions`
- `-SkipShareConfiguration`
- `-SkipAclConfiguration`
- `-Tee`
- Standard `-WhatIf`, `-Confirm`, `-Verbose`

`New-ShareGroup`:

- `-CreateAdminFullGroup`
- `-Tee`
- Standard `-WhatIf`, `-Confirm`, `-Verbose`

`Get-ShareAclReport`:

- `-IncludeInherited`
- `-OutputFolder <path>`
- `-OutputFormat Csv|Json|Both|None`
- `-PassThru`
- `-Tee`

`Test-ShareConfiguration`:

- `-IncludeDisabledPrograms`

`Restore-ShareSetupAcl`:

- `-Tee`
- Standard `-WhatIf`, `-Confirm`, `-Verbose`

### Logging, Artifacts, and Restore

Run outputs are created under `Settings.Logging.LogRoot` (default `C:\Temp\Logs\ShareSetup`) in timestamped folders.

Typical files:

- `run.log`
- `operations.csv`
- `acl-snapshot-map.csv`
- `ACL-*.clixml`

Restore example:

```powershell
Restore-ShareSetupAcl -RunFolder 'C:\Temp\Logs\ShareSetup\20260519-210045' -WhatIf -Tee
```

Remove `-WhatIf` to perform the restore.

### ACL Reporting

Report command:

```powershell
Get-ShareAclReport -ConfigPath .\ShareSetup\config\ShareSetup.Advanced.config.psd1 -OutputFormat Both -Tee
```

Outputs:

- `ACL-Detailed.csv` and/or `ACL-Detailed.json`
- `ACL-Summary.csv` and/or `ACL-Summary.json`
- `acl-report.log`

Advanced summary includes subfolder compliance fields such as:

- `IsSubfolder`
- `HasExpectedTraverse`
- `Sensitive`
- `SensitiveInheritanceCompliant`
- `ExpectedReadIdentities`, `ExpectedModifyIdentities`, `ExpectedTraverseIdentities`
- `MissingReadIdentities`, `MissingModifyIdentities`, `MissingTraverseIdentities`

### Suggested Rollout

1. Start with a pilot program list.
2. Run `Test-ShareConfiguration`.
3. Run group provisioning with `-WhatIf`, then apply.
4. Run setup with `-WhatIf`, then apply in `AddOnly` mode.
5. Review ACL reports with representative users.
6. Move to enforce behavior only after validation.
