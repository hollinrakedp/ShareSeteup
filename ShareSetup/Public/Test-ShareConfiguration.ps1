function Test-ShareConfiguration {
    <#
    .SYNOPSIS
    Validates ShareSetup configuration without making changes.

    .DESCRIPTION
    Performs structural and semantic validation for Basic and Advanced configuration files.
    This command does not create AD groups, shares, folders, or ACLs.

    .NOTES
    Name       : Test-ShareConfiguration
    Author     : Darren Hollinrake
    Version    : 1.0
    DateCreated: 2026-05-24
    DateUpdated:

    .PARAMETER ConfigPath
    Path to PSD1 configuration file.

    .PARAMETER IncludeDisabledPrograms
    Includes disabled programs in advanced reference validation.

    .EXAMPLE
    Validates a basic configuration file and returns a summary object.
    .\Test-ShareConfiguration.ps1 -ConfigPath .\ShareSetup\config\ShareSetup.Basic.config.psd1

    .EXAMPLE
    Validates an advanced configuration file including disabled programs.
    .\Test-ShareConfiguration.ps1 -ConfigPath .\ShareSetup\config\ShareSetup.Advanced.config.psd1 -IncludeDisabledPrograms
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$ConfigPath,

        [Parameter()]
        [switch]$IncludeDisabledPrograms
    )

    Set-StrictMode -Version Latest
    $ErrorActionPreference = 'Stop'

    if (-not (Test-Path -LiteralPath $ConfigPath -PathType Leaf)) {
        throw "Config not found: $ConfigPath"
    }

    $Configuration = Import-PowerShellDataFile -LiteralPath $ConfigPath
    if (-not $Configuration.Settings) {
        throw 'Config is missing Settings block.'
    }

    $Settings = $Configuration.Settings
    $ProgramRows = @($Configuration.Programs)
    if ($ProgramRows.Count -eq 0) {
        throw 'Config must contain at least one program in Programs.'
    }

    $ConfigurationType = [string]$Settings.ConfigurationType
    if ([string]::IsNullOrWhiteSpace($ConfigurationType)) {
        throw 'Settings.ConfigurationType is required. Allowed values: Basic, Advanced.'
    }
    if ($ConfigurationType -notin @('Basic', 'Advanced')) {
        throw "Settings.ConfigurationType '$ConfigurationType' is invalid. Allowed values: Basic, Advanced."
    }

    foreach ($RequiredSettingKey in @('RootPath', 'ShareName', 'DomainNetBIOSName', 'AdminFullGroupName')) {
        $RequiredValue = [string]$Settings.$RequiredSettingKey
        if ([string]::IsNullOrWhiteSpace($RequiredValue)) {
            throw "Settings.$RequiredSettingKey is required."
        }
    }

    if (-not $Settings.GroupSettings) {
        throw 'Settings.GroupSettings is required.'
    }
    if (-not $Settings.GroupSettings.NameTemplate) {
        throw 'Settings.GroupSettings.NameTemplate is required.'
    }

    foreach ($RequiredTemplateKey in @('Read', 'Modify', 'Users', 'Owner')) {
        $TemplateValue = [string]$Settings.GroupSettings.NameTemplate.$RequiredTemplateKey
        if ([string]::IsNullOrWhiteSpace($TemplateValue)) {
            throw "Settings.GroupSettings.NameTemplate.$RequiredTemplateKey is required."
        }
    }

    $ProgramCount = 0
    $EnabledProgramCount = 0
    $SubfolderCount = 0

    foreach ($ProgramRow in $ProgramRows) {
        $Program = Convert-ProgramConfigToObject -ProgramRow $ProgramRow
        $ProgramCount++

        if ($Program.Enabled) {
            $EnabledProgramCount++
        }

        if ($ConfigurationType -eq 'Advanced') {
            if ($IncludeDisabledPrograms -or $Program.Enabled) {
                $null = Test-AdvancedProgramConfiguration -Program $Program -Settings $Settings -DomainNetBIOSName ([string]$Settings.DomainNetBIOSName)
            }

            foreach ($Subfolder in @($Program.Subfolders)) {
                if ($IncludeDisabledPrograms -or $Subfolder.Enabled) {
                    $SubfolderCount++
                }
            }
        }
    }

    [pscustomobject]@{
        ConfigPath           = $ConfigPath
        ConfigurationType    = $ConfigurationType
        ProgramCount         = $ProgramCount
        EnabledProgramCount  = $EnabledProgramCount
        SubfolderCount       = $SubfolderCount
        Valid                = $true
        Timestamp            = Get-Date
    }
}

