function Invoke-ShareSetup {
    <#
    .SYNOPSIS
    Creates and configures file share folders and ACL model for program shares from PSD1 config.

    .DESCRIPTION
    This script reads a PSD1 configuration file and applies an idempotent share and NTFS permission model.
    It configures SMB share and NTFS permissions for Program share folders.

    AD group creation is handled separately by New-ShareGroup.

    Re-running is safe. Every change is logged into a run folder with pre-change ACL snapshots to support restore.

    .NOTES
    Name       : Invoke-ShareSetup
    Author     : Darren Hollinrake
    Version    : 1.0
    DateCreated: 2026-05-19
    DateUpdated:

    .PARAMETER ConfigPath
    Path to PSD1 configuration file.

    .PARAMETER RemoveUnmanagedPermissions
    When specified, enforces ACLs by removing explicit allow entries not in preserve list and not managed principals.
    When omitted, only missing entries are added (non-destructive).

    .PARAMETER SkipShareConfiguration
    Skips SMB share creation/configuration operations.

    .PARAMETER SkipAclConfiguration
    Skips NTFS ACL operations.

    .PARAMETER Tee
    Writes log entries to both log file and host output with reduced verbose noise.

    .EXAMPLE
    Previews all share and ACL changes without applying them.
    .\Invoke-ShareSetup.ps1 -ConfigPath .\ShareSetup\config\ShareSetup.Basic.config.psd1 -WhatIf -Verbose

    .EXAMPLE
    Applies setup and enforces removal of unmanaged explicit allow ACL entries.
    .\Invoke-ShareSetup.ps1 -ConfigPath .\ShareSetup\config\ShareSetup.Advanced.config.psd1 -RemoveUnmanagedPermissions -Verbose

    #>
    [CmdletBinding(SupportsShouldProcess = $true, ConfirmImpact = 'High')]
    param(
        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$ConfigPath,

        [Parameter()]
        [switch]$RemoveUnmanagedPermissions,

        [Parameter()]
        [switch]$SkipShareConfiguration,

        [Parameter()]
        [switch]$SkipAclConfiguration,

        [Parameter()]
        [switch]$Tee
    )

    Set-StrictMode -Version Latest
    $ErrorActionPreference = 'Stop'
    $script:UseLogTee = [bool]$Tee

    try {
        if (-not (Test-Path -LiteralPath $ConfigPath -PathType Leaf)) {
            throw "Config not found: $ConfigPath"
        }

        $Config = Import-PowerShellDataFile -LiteralPath $ConfigPath
        if (-not $Config.Settings) {
            throw 'Config is missing Settings block.'
        }

        $Settings = $Config.Settings
        $Programs = @($Config.Programs)
        if ($Programs.Count -eq 0) {
            throw 'Config must contain at least one program in Programs.'
        }

        $ConfigurationType = [string]$Settings.ConfigurationType
        if ([string]::IsNullOrWhiteSpace($ConfigurationType)) {
            throw 'Settings.ConfigurationType is required. Allowed values: Basic, Advanced.'
        }
        if ($ConfigurationType -notin @('Basic', 'Advanced')) {
            throw "Settings.ConfigurationType '$ConfigurationType' is invalid. Allowed values: Basic, Advanced."
        }

        $RunId = Get-Date -Format 'yyyyMMdd-HHmmss'
        $LogRoot = $Settings.Logging.LogRoot
        if ([string]::IsNullOrWhiteSpace($LogRoot)) {
            $LogRoot = 'C:\Temp\Logs\ShareSetup'
        }

        $script:RunFolder = Join-Path -Path $LogRoot -ChildPath $RunId
        New-Item -Path $script:RunFolder -ItemType Directory -Force | Out-Null

        $script:LogPath = $script:RunFolder
        $script:LogFile = 'run.log'
        $script:LogFilePath = Join-Path -Path $script:LogPath -ChildPath $script:LogFile
        $script:OpCsvPath = Join-Path -Path $script:RunFolder -ChildPath 'operations.csv'
        $script:SnapshotMapPath = Join-Path -Path $script:RunFolder -ChildPath 'acl-snapshot-map.csv'
        $script:KeepAclSnapshotXml = [bool]$Settings.Logging.KeepAclSnapshotXml
        $script:KeepOperationLogCsv = [bool]$Settings.Logging.KeepOperationLogCsv

        if ($script:KeepOperationLogCsv) {
            [pscustomobject]@{
                Timestamp = Get-Date
                Level     = 'INFO'
                Action    = 'RunStart'
                Target    = ''
                Message   = 'Run started.'
            } | Export-Csv -LiteralPath $script:OpCsvPath -NoTypeInformation
        }

        if ($script:KeepAclSnapshotXml) {
            Set-Content -LiteralPath $script:SnapshotMapPath -Value '"SnapshotName","SnapshotPath","TargetPath"' -Encoding UTF8
        }

        Write-RunLog -Level INFO -Action 'RunStart' -Message "Run folder: $script:RunFolder"

        $needsSmb = -not $SkipShareConfiguration
        Get-RequiredModule -NeedsAd $false -NeedsSmb $needsSmb

        $RootPath = [string]$Settings.RootPath
        $ShareName = [string]$Settings.ShareName
        $Domain = [string]$Settings.DomainNetBIOSName
        $AdminGroupName = [string]$Settings.AdminFullGroupName

        if ([string]::IsNullOrWhiteSpace($RootPath)) { throw 'Settings.RootPath is required.' }
        if ([string]::IsNullOrWhiteSpace($ShareName)) { throw 'Settings.ShareName is required.' }
        if ([string]::IsNullOrWhiteSpace($Domain)) { throw 'Settings.DomainNetBIOSName is required.' }
        if ([string]::IsNullOrWhiteSpace($AdminGroupName)) { throw 'Settings.AdminFullGroupName is required.' }

        if (-not $SkipAclConfiguration) {
            $AdminIdentityCheck = '{0}\{1}' -f $Domain, $AdminGroupName
            try {
                $null = ([System.Security.Principal.NTAccount]$AdminIdentityCheck).Translate([System.Security.Principal.SecurityIdentifier])
            }
            catch {
                throw "AdminFullGroupName '$AdminGroupName' (as '$AdminIdentityCheck') could not be resolved in AD. Create the group before running Invoke-ShareSetup."
            }
            Write-RunLog -Level INFO -Action 'AdminGroupCheck' -Target $AdminIdentityCheck -Message 'Admin group resolved successfully.'
        }

        New-DirectoryIfMissing -Path $RootPath

        $DomainUsersIdentity = '{0}\Domain Users' -f $Domain
        $AdminIdentity = '{0}\{1}' -f $Domain, $AdminGroupName

        $PermMode = [string]$Settings.PermissionSettings.Mode
        $Enforce = $false
        if ($RemoveUnmanagedPermissions -or ($PermMode -ieq 'Enforce')) {
            $Enforce = $true
        }

        $PreserveIdentitySet = New-CaseInsensitiveSet
        foreach ($p in @($Settings.PermissionSettings.PreserveBuiltInPrincipals)) {
            if (-not [string]::IsNullOrWhiteSpace([string]$p)) {
                [void]$PreserveIdentitySet.Add([string]$p)
            }
        }

        $RootManagedSidSet = $null
        if (-not $SkipAclConfiguration) {
            $RootManagedSidSet = Get-ManagedSidSet -ManagedPrincipals @($AdminIdentity, $DomainUsersIdentity) -Context 'Root ACL managed principals'
        }

        if (-not $SkipShareConfiguration -and $Settings.ShareSettings.CreateOrUpdateShare) {
            Set-ProgramShare -ShareName $ShareName -RootPath $RootPath -ShareSettings $Settings.ShareSettings
        }

        if (-not $SkipAclConfiguration) {
            Set-RootAcl -RootPath $RootPath -DomainNetBIOSName $Domain -AdminGroupName $AdminGroupName -DomainUsersIdentity $DomainUsersIdentity -ManagedSidSet $RootManagedSidSet -PreserveIdentitySet $PreserveIdentitySet -Enforce $Enforce
        }

        $ManagedPrincipalNames = New-Object 'System.Collections.Generic.List[string]'
        $ManagedPrincipalNames.Add($AdminIdentity)
        $ManagedPrincipalNames.Add($DomainUsersIdentity)

        foreach ($Row in $Programs) {
            $Program = Convert-ProgramConfigToObject -ProgramRow $Row
            if (-not $Program.Enabled) {
                Write-RunLog -Level INFO -Action 'ProgramSkip' -Target $Program.Name -Message 'Program disabled; skipped.'
                continue
            }

            if ($ConfigurationType -eq 'Advanced') {
                $null = Test-AdvancedProgramConfiguration -Program $Program -Settings $Settings -DomainNetBIOSName $Domain
            }

            $ProgramPath = Join-Path -Path $RootPath -ChildPath $Program.Path
            New-DirectoryIfMissing -Path $ProgramPath

            $ReadName = [string]::Format($Settings.GroupSettings.NameTemplate.Read, $Program.Name)
            $ModifyName = [string]::Format($Settings.GroupSettings.NameTemplate.Modify, $Program.Name)

            $ReadIdentity = '{0}\{1}' -f $Domain, $ReadName
            $ModifyIdentity = '{0}\{1}' -f $Domain, $ModifyName

            $ManagedPrincipalNames.Add($ReadIdentity)
            $ManagedPrincipalNames.Add($ModifyIdentity)

            $UsersName = [string]::Format($Settings.GroupSettings.NameTemplate.Users, $Program.Name)
            $OwnerName = [string]::Format($Settings.GroupSettings.NameTemplate.Owner, $Program.Name)
            $ManagedPrincipalNames.Add(('{0}\{1}' -f $Domain, $UsersName))
            $ManagedPrincipalNames.Add(('{0}\{1}' -f $Domain, $OwnerName))

            if (-not $SkipAclConfiguration) {
                $ManagedSidSet = Get-ManagedSidSet -ManagedPrincipals $ManagedPrincipalNames.ToArray() -Context ("Program '$($Program.Name)' folder ACL managed principals")

                $ProgramFolderAclParams = @{
                    ProgramPath         = $ProgramPath
                    ReadIdentity        = $ReadIdentity
                    ModifyIdentity      = $ModifyIdentity
                    ManagedSidSet       = $ManagedSidSet
                    PreserveIdentitySet = $PreserveIdentitySet
                    Enforce             = $Enforce
                }
                Set-ProgramFolderAcl @ProgramFolderAclParams
            }

            if ($ConfigurationType -eq 'Advanced') {
                foreach ($Subfolder in @($Program.Subfolders)) {
                    if (-not $Subfolder.Enabled) {
                        continue
                    }

                    $SubfolderPath = Join-Path -Path $ProgramPath -ChildPath $Subfolder.Name
                    New-DirectoryIfMissing -Path $SubfolderPath
                    Write-RunLog -Level INFO -Action 'SubfolderScaffold' -Target $SubfolderPath -Message "Advanced config: ensured subfolder '$($Subfolder.Name)' exists."

                    if (-not $SkipAclConfiguration) {
                        $ContractorCompanyNames = @()
                        foreach ($ContractorCompany in @($Program.ContractorCompanies)) {
                            if ($ContractorCompany -and -not [string]::IsNullOrWhiteSpace([string]$ContractorCompany.Company)) {
                                $ContractorCompanyNames += [string]$ContractorCompany.Company
                            }
                        }

                        $ReadReferenceList = @($Subfolder.Access.Read)
                        $ModifyReferenceList = @($Subfolder.Access.Modify)
                        $TraverseReferenceList = @($Subfolder.Access.Traverse)

                        if ($ReadReferenceList.Count -eq 0) {
                            $ReadReferenceList = @('Role:Users')
                        }

                        $SubfolderReadIdentities = New-Object 'System.Collections.Generic.List[string]'
                        foreach ($ReadReference in $ReadReferenceList) {
                            $ResolvedIdentity = Resolve-AdvancedPrincipalIdentity -Reference ([string]$ReadReference) -ProgramName $Program.Name -DomainNetBIOSName $Domain -NameTemplate $Settings.GroupSettings.NameTemplate -ContractorCompanyNames $ContractorCompanyNames
                            if (-not [string]::IsNullOrWhiteSpace($ResolvedIdentity)) {
                                $SubfolderReadIdentities.Add($ResolvedIdentity)
                                $ManagedPrincipalNames.Add($ResolvedIdentity)
                            }
                        }

                        $SubfolderModifyIdentities = New-Object 'System.Collections.Generic.List[string]'
                        foreach ($ModifyReference in $ModifyReferenceList) {
                            $ResolvedIdentity = Resolve-AdvancedPrincipalIdentity -Reference ([string]$ModifyReference) -ProgramName $Program.Name -DomainNetBIOSName $Domain -NameTemplate $Settings.GroupSettings.NameTemplate -ContractorCompanyNames $ContractorCompanyNames
                            if (-not [string]::IsNullOrWhiteSpace($ResolvedIdentity)) {
                                $SubfolderModifyIdentities.Add($ResolvedIdentity)
                                $ManagedPrincipalNames.Add($ResolvedIdentity)
                            }
                        }

                        if ($TraverseReferenceList.Count -eq 0) {
                            $TraverseReferenceList = @($ReadReferenceList + $ModifyReferenceList)
                        }

                        $TraverseIdentityList = New-Object 'System.Collections.Generic.List[string]'
                        foreach ($TraverseReference in $TraverseReferenceList) {
                            $ResolvedIdentity = Resolve-AdvancedPrincipalIdentity -Reference ([string]$TraverseReference) -ProgramName $Program.Name -DomainNetBIOSName $Domain -NameTemplate $Settings.GroupSettings.NameTemplate -ContractorCompanyNames $ContractorCompanyNames
                            if (-not [string]::IsNullOrWhiteSpace($ResolvedIdentity)) {
                                $TraverseIdentityList.Add($ResolvedIdentity)
                                $ManagedPrincipalNames.Add($ResolvedIdentity)
                            }
                        }

                        $SubfolderManagedSidSet = Get-ManagedSidSet -ManagedPrincipals $ManagedPrincipalNames.ToArray() -Context ("Program '$($Program.Name)' subfolder '$($Subfolder.Name)' ACL managed principals")

                        $SubfolderAclParams = @{
                            ProgramPath         = $ProgramPath
                            SubfolderPath       = $SubfolderPath
                            AdminIdentity       = $AdminIdentity
                            Sensitive           = [bool]$Subfolder.Sensitive
                            ReadIdentities      = $SubfolderReadIdentities.ToArray()
                            ModifyIdentities    = $SubfolderModifyIdentities.ToArray()
                            TraverseIdentities  = $TraverseIdentityList.ToArray()
                            ManagedSidSet       = $SubfolderManagedSidSet
                            PreserveIdentitySet = $PreserveIdentitySet
                            Enforce             = $Enforce
                        }
                        Set-ProgramSubfolderAcl @SubfolderAclParams
                    }
                }
            }
        }

        Write-RunLog -Level INFO -Action 'RunComplete' -Message 'Program share setup completed successfully.'
    }
    catch {
        Write-RunLog -Level ERROR -Action 'RunFailed' -Message $_.Exception.Message
        throw
    }
}

