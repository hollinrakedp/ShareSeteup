function Get-ShareAclReport {
    <#
    .SYNOPSIS
    Generates ACL reports for Program share root and configured program folders.

    .DESCRIPTION
    Reads the Program share PSD1 config and reports ACL posture for root and each program folder.
    Creates two datasets:
    - Detailed ACE report (one row per ACE)
    - Folder summary report (expected principals present/missing)

    This script is read-only and can export to CSV and/or JSON.

    .NOTES
    Name       : Get-ShareAclReport
    Author     : Darren Hollinrake
    Version    : 1.0
    DateCreated: 2026-05-19
    DateUpdated:

    .PARAMETER ConfigPath
    Path to Program share PSD1 configuration.

    .PARAMETER IncludeInherited
    Include inherited ACEs in detailed output.

    .PARAMETER OutputFolder
    Optional output folder for report files.
    Defaults to a timestamped folder under C:\Temp\Logs\ShareSetup.

    .PARAMETER OutputFormat
    Csv, Json, Both, or None.

    .PARAMETER PassThru
    When specified, outputs the summary report objects to pipeline.

    .PARAMETER Tee
    Writes log entries to both log file and host output with reduced verbose noise.

    .EXAMPLE
    Generates both CSV and JSON ACL reports using standard verbose output.
    .\Get-ShareAclReport.ps1 -ConfigPath .\ShareSetup\config\ShareSetup.Basic.config.psd1 -OutputFormat Both -Verbose

    .EXAMPLE
    Generates both CSV and JSON ACL reports while mirroring log output to the host.
    .\Get-ShareAclReport.ps1 -ConfigPath .\ShareSetup\config\ShareSetup.Advanced.config.psd1 -OutputFormat Both -Tee

    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$ConfigPath,

        [Parameter()]
        [switch]$IncludeInherited,

        [Parameter()]
        [string]$OutputFolder,

        [Parameter()]
        [ValidateSet('Csv', 'Json', 'Both', 'None')]
        [string]$OutputFormat = 'Both',

        [Parameter()]
        [switch]$PassThru,

        [Parameter()]
        [switch]$Tee
    )

    Set-StrictMode -Version Latest
    $ErrorActionPreference = 'Stop'

    if (-not (Test-Path -LiteralPath $ConfigPath -PathType Leaf)) {
        throw "Config not found: $ConfigPath"
    }

    $Config = Import-PowerShellDataFile -LiteralPath $ConfigPath
    $Settings = $Config.Settings
    $Programs = @($Config.Programs)

    if (-not $Settings) {
        throw 'Config is missing Settings block.'
    }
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
    if ([string]::IsNullOrWhiteSpace($OutputFolder)) {
        $LogRoot = $Settings.Logging.LogRoot
        if ([string]::IsNullOrWhiteSpace($LogRoot)) {
            $LogRoot = 'C:\Temp\Logs\ShareSetup'
        }
        $OutputFolder = Join-Path -Path $LogRoot -ChildPath ("AclReport-$RunId")
    }

    if (-not (Test-Path -LiteralPath $OutputFolder -PathType Container)) {
        New-Item -Path $OutputFolder -ItemType Directory -Force | Out-Null
    }

    $Script:LogPath = $OutputFolder
    $Script:LogFile = 'acl-report.log'
    $LogSplat = @{
        LogPath = $Script:LogPath
        LogFile = $Script:LogFile
        Tee     = [bool]$Tee
    }
    Write-LogEntry @LogSplat -StartLog

    $RootPath = [string]$Settings.RootPath
    $Domain = [string]$Settings.DomainNetBIOSName
    $AdminGroupName = [string]$Settings.AdminFullGroupName

    if ([string]::IsNullOrWhiteSpace($RootPath)) { throw 'Settings.RootPath is required.' }
    if ([string]::IsNullOrWhiteSpace($Domain)) { throw 'Settings.DomainNetBIOSName is required.' }
    if ([string]::IsNullOrWhiteSpace($AdminGroupName)) { throw 'Settings.AdminFullGroupName is required.' }

    if (-not (Test-Path -LiteralPath $RootPath -PathType Container)) {
        throw "Root path not found: $RootPath"
    }

    $detailed = New-Object 'System.Collections.Generic.List[object]'
    $summary = New-Object 'System.Collections.Generic.List[object]'

    $DomainUsersIdentity = '{0}\Domain Users' -f $Domain
    $AdminIdentity = '{0}\{1}' -f $Domain, $AdminGroupName

    $Targets = New-Object 'System.Collections.Generic.List[object]'
    $Targets.Add([pscustomobject]@{
            DisplayName = '<ROOT>'
            ProgramName = ''
            Path = $RootPath
            IsRoot = $true
            IsSubfolder = $false
            Sensitive = $false
            ProgramPath = ''
            Subfolder = $null
            ContractorCompanyNames = @()
        })

    foreach ($Row in $Programs) {
        $Program = Convert-ProgramConfigToObject -ProgramRow $Row
        if (-not $Program.Enabled) {
            continue
        }

        if ($ConfigurationType -eq 'Advanced') {
            $null = Test-AdvancedProgramConfiguration -Program $Program -Settings $Settings -DomainNetBIOSName $Domain
        }

        $ProgramPath = Join-Path -Path $RootPath -ChildPath $Program.Path
        $ProgramContractorCompanyNames = @()
        foreach ($ContractorCompany in @($Program.ContractorCompanies)) {
            if ($ContractorCompany -and -not [string]::IsNullOrWhiteSpace([string]$ContractorCompany.Company)) {
                $ProgramContractorCompanyNames += [string]$ContractorCompany.Company
            }
        }

        $Targets.Add([pscustomobject]@{
                DisplayName = $Program.Name
                ProgramName = $Program.Name
                Path = $ProgramPath
                IsRoot = $false
                IsSubfolder = $false
                Sensitive = $false
                ProgramPath = $ProgramPath
                Subfolder = $null
                ContractorCompanyNames = $ProgramContractorCompanyNames
            })

        if ($ConfigurationType -eq 'Advanced') {
            foreach ($Subfolder in @($Program.Subfolders)) {
                if (-not $Subfolder.Enabled) {
                    continue
                }

                $SubfolderPath = Join-Path -Path $ProgramPath -ChildPath $Subfolder.Name
                $Targets.Add([pscustomobject]@{
                        DisplayName = "$($Program.Name)::$($Subfolder.Name)"
                        ProgramName = $Program.Name
                        Path = $SubfolderPath
                        IsRoot = $false
                        IsSubfolder = $true
                        Sensitive = [bool]$Subfolder.Sensitive
                        ProgramPath = $ProgramPath
                        Subfolder = $Subfolder
                        ContractorCompanyNames = $ProgramContractorCompanyNames
                    })
            }
        }
    }

    foreach ($Target in $Targets) {
        if (-not (Test-Path -LiteralPath $Target.Path -PathType Container)) {
            Write-LogEntry @LogSplat -LogLevel WARN -LogMessage "Skipping missing folder: $($Target.Path)"
            continue
        }

        $Acl = Get-Acl -LiteralPath $Target.Path
        $Rules = @($Acl.Access)

        $ProgramName = $Target.DisplayName
        $IsRoot = [bool]$Target.IsRoot
        $IsSubfolder = [bool]$Target.IsSubfolder

        $ReadIdentity = $null
        $ModifyIdentity = $null
        $HasReadGroup = $null
        $HasModifyGroup = $null
        $HasExpectedTraverse = $null
        $Sensitive = $null
        $SensitiveInheritanceCompliant = $null
        $ExpectedReadIdentityList = @()
        $ExpectedModifyIdentityList = @()
        $ExpectedTraverseIdentityList = @()
        $MissingReadIdentityList = @()
        $MissingModifyIdentityList = @()
        $MissingTraverseIdentityList = @()

        if (-not $IsRoot -and -not $IsSubfolder) {
            $ReadName = [string]::Format($Settings.GroupSettings.NameTemplate.Read, $Target.ProgramName)
            $ModifyName = [string]::Format($Settings.GroupSettings.NameTemplate.Modify, $Target.ProgramName)
            $ReadIdentity = '{0}\{1}' -f $Domain, $ReadName
            $ModifyIdentity = '{0}\{1}' -f $Domain, $ModifyName
        }

        if ($IsSubfolder) {
            $Subfolder = $Target.Subfolder
            $ContractorCompanyNames = @($Target.ContractorCompanyNames)

            $ReadReferenceList = @($Subfolder.Access.Read)
            $ModifyReferenceList = @($Subfolder.Access.Modify)
            $TraverseReferenceList = @($Subfolder.Access.Traverse)

            if ($ReadReferenceList.Count -eq 0) {
                $ReadReferenceList = @('Role:Users')
            }
            if ($TraverseReferenceList.Count -eq 0) {
                $TraverseReferenceList = @($ReadReferenceList + $ModifyReferenceList)
            }

            foreach ($ReadReference in $ReadReferenceList) {
                $ExpectedReadIdentityList += Resolve-AdvancedPrincipalIdentity -Reference ([string]$ReadReference) -ProgramName $Target.ProgramName -DomainNetBIOSName $Domain -NameTemplate $Settings.GroupSettings.NameTemplate -ContractorCompanyNames $ContractorCompanyNames
            }
            foreach ($ModifyReference in $ModifyReferenceList) {
                $ExpectedModifyIdentityList += Resolve-AdvancedPrincipalIdentity -Reference ([string]$ModifyReference) -ProgramName $Target.ProgramName -DomainNetBIOSName $Domain -NameTemplate $Settings.GroupSettings.NameTemplate -ContractorCompanyNames $ContractorCompanyNames
            }
            foreach ($TraverseReference in $TraverseReferenceList) {
                $ExpectedTraverseIdentityList += Resolve-AdvancedPrincipalIdentity -Reference ([string]$TraverseReference) -ProgramName $Target.ProgramName -DomainNetBIOSName $Domain -NameTemplate $Settings.GroupSettings.NameTemplate -ContractorCompanyNames $ContractorCompanyNames
            }

            $ExpectedReadIdentityList = @($ExpectedReadIdentityList | Sort-Object -Unique)
            $ExpectedModifyIdentityList = @($ExpectedModifyIdentityList | Sort-Object -Unique)
            $ExpectedTraverseIdentityList = @($ExpectedTraverseIdentityList | Sort-Object -Unique)

            foreach ($ExpectedReadIdentity in $ExpectedReadIdentityList) {
                if (-not (Test-ExpectedAclPrincipal -Rules $Rules -Identity $ExpectedReadIdentity -ExpectedRight 'ReadAndExecute')) {
                    $MissingReadIdentityList += $ExpectedReadIdentity
                }
            }
            foreach ($ExpectedModifyIdentity in $ExpectedModifyIdentityList) {
                if (-not (Test-ExpectedAclPrincipal -Rules $Rules -Identity $ExpectedModifyIdentity -ExpectedRight 'Modify')) {
                    $MissingModifyIdentityList += $ExpectedModifyIdentity
                }
            }

            $ProgramAcl = Get-Acl -LiteralPath $Target.ProgramPath
            $ProgramRules = @($ProgramAcl.Access)
            foreach ($ExpectedTraverseIdentity in $ExpectedTraverseIdentityList) {
                if (-not (Test-ExpectedAclPrincipal -Rules $ProgramRules -Identity $ExpectedTraverseIdentity -ExpectedRight 'ReadAndExecute')) {
                    $MissingTraverseIdentityList += $ExpectedTraverseIdentity
                }
            }

            $HasReadGroup = ($MissingReadIdentityList.Count -eq 0)
            $HasModifyGroup = ($MissingModifyIdentityList.Count -eq 0)
            $HasExpectedTraverse = ($MissingTraverseIdentityList.Count -eq 0)
            $Sensitive = [bool]$Subfolder.Sensitive
            $SensitiveInheritanceCompliant = if ($Sensitive) { [bool]$Acl.AreAccessRulesProtected } else { -not [bool]$Acl.AreAccessRulesProtected }
        }

        foreach ($Rule in $Rules) {
            if (-not $IncludeInherited -and $Rule.IsInherited) {
                continue
            }

            $Detailed.Add([pscustomobject]@{
                    ProgramName      = $ProgramName
                    IsRoot           = $IsRoot
                    Path             = $Target.Path
                    Identity         = $Rule.IdentityReference.Value
                    AccessType       = $Rule.AccessControlType.ToString()
                    Rights           = $Rule.FileSystemRights.ToString()
                    IsInherited      = [bool]$Rule.IsInherited
                    InheritanceFlags = $Rule.InheritanceFlags.ToString()
                    PropagationFlags = $Rule.PropagationFlags.ToString()
                }) | Out-Null
        }

        $RootHasDomainUsers = Test-ExpectedAclPrincipal -Rules $Rules -Identity $DomainUsersIdentity -ExpectedRight 'ReadAndExecute'
        $HasAdminFull = Test-ExpectedAclPrincipal -Rules $Rules -Identity $AdminIdentity -ExpectedRight 'FullControl'
        if (-not $IsRoot -and -not $IsSubfolder) {
            $HasReadGroup = Test-ExpectedAclPrincipal -Rules $Rules -Identity $ReadIdentity -ExpectedRight 'ReadAndExecute'
            $HasModifyGroup = Test-ExpectedAclPrincipal -Rules $Rules -Identity $ModifyIdentity -ExpectedRight 'Modify'
        }

        $summary.Add([pscustomobject]@{
                ProgramName           = $ProgramName
                IsRoot                = $IsRoot
            IsSubfolder           = $IsSubfolder
                Path                  = $Target.Path
                AclProtected          = [bool]$Acl.AreAccessRulesProtected
                HasDomainUsersRead    = $RootHasDomainUsers
                HasAdminFullControl   = $HasAdminFull
                HasProgramReadGroup   = $HasReadGroup
                HasProgramModifyGroup = $HasModifyGroup
            HasExpectedTraverse   = $HasExpectedTraverse
            Sensitive             = $Sensitive
            SensitiveInheritanceCompliant = $SensitiveInheritanceCompliant
            ExpectedReadIdentities = ($ExpectedReadIdentityList -join '; ')
            ExpectedModifyIdentities = ($ExpectedModifyIdentityList -join '; ')
            ExpectedTraverseIdentities = ($ExpectedTraverseIdentityList -join '; ')
            MissingReadIdentities  = ($MissingReadIdentityList -join '; ')
            MissingModifyIdentities = ($MissingModifyIdentityList -join '; ')
            MissingTraverseIdentities = ($MissingTraverseIdentityList -join '; ')
            }) | Out-Null
    }

    $detailedCsv = Join-Path -Path $OutputFolder -ChildPath 'ACL-Detailed.csv'
    $summaryCsv = Join-Path -Path $OutputFolder -ChildPath 'ACL-Summary.csv'
    $detailedJson = Join-Path -Path $OutputFolder -ChildPath 'ACL-Detailed.json'
    $summaryJson = Join-Path -Path $OutputFolder -ChildPath 'ACL-Summary.json'

    switch ($OutputFormat) {
        'Csv' {
            $detailed | Export-Csv -LiteralPath $detailedCsv -NoTypeInformation
            $summary | Export-Csv -LiteralPath $summaryCsv -NoTypeInformation
        }
        'Json' {
            $detailed | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $detailedJson -Encoding UTF8
            $summary | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $summaryJson -Encoding UTF8
        }
        'Both' {
            $detailed | Export-Csv -LiteralPath $detailedCsv -NoTypeInformation
            $summary | Export-Csv -LiteralPath $summaryCsv -NoTypeInformation
            $detailed | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $detailedJson -Encoding UTF8
            $summary | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $summaryJson -Encoding UTF8
        }
    }

    Write-LogEntry @LogSplat -LogLevel INFO -LogMessage "ACL report complete. Output folder: $OutputFolder"
    Write-LogEntry @LogSplat -StopLog

    if ($PassThru) {
        $summary
    }
}

