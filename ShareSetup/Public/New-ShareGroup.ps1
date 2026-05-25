function New-ShareGroup {
    <#
    .SYNOPSIS
    Creates or verifies Program Share AD groups from configuration.

    .DESCRIPTION
    Reads the ShareSetup PSD1 configuration and creates/verifies per-program AD groups,
    including group nesting and managed-by settings, without creating shares or modifying NTFS ACLs.

    Use this command when AD group administration is delegated separately from file server administration.

    .NOTES
    Name       : New-ShareGroup
    Author     : Darren Hollinrake
    Version    : 1.0
    DateCreated: 2026-05-19
    DateUpdated:

    .PARAMETER ConfigPath
    Path to PSD1 configuration file.

    .PARAMETER CreateAdminFullGroup
    Creates or verifies the Settings.AdminFullGroupName AD group before per-program groups are processed.

    .PARAMETER Tee
    Writes log entries to both log file and host output with reduced verbose noise.

    .EXAMPLE
    Previews per-program AD group creation, nesting, and ownership changes.
    .\New-ShareGroup.ps1 -ConfigPath .\ShareSetup\config\ShareSetup.Basic.config.psd1 -WhatIf -Verbose

    .EXAMPLE
    Creates or verifies per-program AD groups and mirrors logs to the host.
    .\New-ShareGroup.ps1 -ConfigPath .\ShareSetup\config\ShareSetup.Basic.config.psd1 -Tee

    .EXAMPLE
    Also creates or verifies the configured AdminFullGroupName before program groups.
    .\New-ShareGroup.ps1 -ConfigPath .\ShareSetup\config\ShareSetup.Advanced.config.psd1 -CreateAdminFullGroup -Tee

    #>
    [CmdletBinding(SupportsShouldProcess = $true, ConfirmImpact = 'High')]
    param(
        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$ConfigPath,

        [Parameter()]
        [switch]$CreateAdminFullGroup,

        [Parameter()]
        [switch]$Tee
    )

    Set-StrictMode -Version Latest
    $ErrorActionPreference = 'Stop'
    $script:UseLogTee = [bool]$Tee

    $script:KeepOperationLogCsv = $false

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

        if (-not $Settings.GroupSettings.CreateGroups) {
            Write-Warning 'Settings.GroupSettings.CreateGroups is set to $false. No AD group changes will be made.'
            return
        }

        $RunId = Get-Date -Format 'yyyyMMdd-HHmmss'
        $LogRoot = $Settings.Logging.LogRoot
        if ([string]::IsNullOrWhiteSpace($LogRoot)) {
            $LogRoot = 'C:\Temp\Logs\ShareSetup'
        }

        $script:RunFolder = Join-Path -Path $LogRoot -ChildPath ("Groups-$RunId")
        New-Item -Path $script:RunFolder -ItemType Directory -Force | Out-Null

        $script:LogPath = $script:RunFolder
        $script:LogFile = 'run.log'
        $script:OpCsvPath = Join-Path -Path $script:RunFolder -ChildPath 'operations.csv'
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

        Write-RunLog -Level INFO -Action 'RunStart' -Message "Run folder: $script:RunFolder"

        Get-RequiredModule -NeedsAd $true -NeedsSmb $false

        if ($CreateAdminFullGroup) {
            $AdminFullGroupName = [string]$Settings.AdminFullGroupName
            if ([string]::IsNullOrWhiteSpace($AdminFullGroupName)) {
                throw 'Settings.AdminFullGroupName is required when -CreateAdminFullGroup is specified.'
            }

            $AdminDescription = ''
            if ($Settings.ContainsKey('GroupSettings') -and $Settings.GroupSettings -and $Settings.GroupSettings.ContainsKey('DescriptionTemplate')) {
                $DescriptionTemplate = $Settings.GroupSettings.DescriptionTemplate
                if ($DescriptionTemplate -is [hashtable]) {
                    if ($DescriptionTemplate.ContainsKey('AdminFull')) {
                        $AdminDescription = [string]$DescriptionTemplate['AdminFull']
                    }
                }
                elseif ($DescriptionTemplate.PSObject.Properties.Match('AdminFull').Count -gt 0) {
                    $AdminDescription = [string]$DescriptionTemplate.AdminFull
                }
            }

            $null = New-AdGroupIfMissing -GroupName $AdminFullGroupName -Scope $Settings.GroupSettings.GroupScope -Category $Settings.GroupSettings.GroupCategory -SearchBase $Settings.GroupSettings.SearchBase -Description $AdminDescription -WhatIf:$WhatIfPreference
            Write-RunLog -Level INFO -Action 'AdminGroupSetupDone' -Target $AdminFullGroupName -Message "Admin full group '$AdminFullGroupName' verified."
        }

        $MemberAttributeGuid = Get-MemberAttributeGuid

        foreach ($Row in $Programs) {
            $Program = Convert-ProgramConfigToObject -ProgramRow $Row
            if (-not $Program.Enabled) {
                Write-RunLog -Level INFO -Action 'ProgramSkip' -Target $Program.Name -Message 'Program disabled; skipped.'
                continue
            }

            if ($ConfigurationType -eq 'Advanced') {
                $null = Test-AdvancedProgramConfiguration -Program $Program -Settings $Settings -DomainNetBIOSName ([string]$Settings.DomainNetBIOSName)
            }

            Set-ProgramGroup -ProgramName $Program.Name -Settings $Settings.GroupSettings -ConfigurationType $ConfigurationType -Program $Program -MemberAttributeGuid $MemberAttributeGuid -Whatif:$WhatIfPreference | Out-Null
            Write-RunLog -Level INFO -Action 'GroupSetupDone' -Target $Program.Name -Message 'Program AD groups verified.'
        }

        Write-RunLog -Level INFO -Action 'RunComplete' -Message 'Program AD group setup completed successfully.'
    }
    catch {
        Write-RunLog -Level ERROR -Action 'RunFailed' -Message $_.Exception.Message
        throw
    }
}

