function Convert-ProgramConfigToObject {
    <#
    .SYNOPSIS
    Normalizes a program row from configuration into a typed object.

    .NOTES
    Name       : Convert-ProgramConfigToObject
    Author     : Darren Hollinrake
    Version    : 1.0
    DateCreated: 2026-05-19
    DateUpdated:
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [hashtable]$ProgramRow
    )

    if (-not $ProgramRow.ContainsKey('Name') -or [string]::IsNullOrWhiteSpace([string]$ProgramRow['Name'])) {
        throw 'Each program entry must contain Name.'
    }

    $PathPart = if (-not $ProgramRow.ContainsKey('Path') -or [string]::IsNullOrWhiteSpace([string]$ProgramRow['Path'])) { [string]$ProgramRow['Name'] } else { [string]$ProgramRow['Path'] }
    $Enabled = if (-not $ProgramRow.ContainsKey('Enabled') -or $null -eq $ProgramRow['Enabled']) { $true } else { [bool]$ProgramRow['Enabled'] }

    $Subfolders = New-Object 'System.Collections.Generic.List[object]'
    $SubfolderRows = @()
    if ($ProgramRow.ContainsKey('Subfolders') -and $null -ne $ProgramRow['Subfolders']) {
        $SubfolderRows = @($ProgramRow['Subfolders'])
    }

    foreach ($SubfolderRow in $SubfolderRows) {
        if (-not $SubfolderRow) {
            continue
        }

        $SubfolderName = [string]$SubfolderRow['Name']
        if ([string]::IsNullOrWhiteSpace($SubfolderName)) {
            throw "Program '$($ProgramRow['Name'])' has a Subfolders entry missing Name."
        }
        if ($SubfolderName.IndexOfAny([char[]]'\\/') -ge 0) {
            throw "Program '$($ProgramRow['Name'])' subfolder '$SubfolderName' is invalid. Subfolder Name must be a single-level folder name without path separators."
        }

        $SubfolderEnabled = if (-not $SubfolderRow.ContainsKey('Enabled') -or $null -eq $SubfolderRow['Enabled']) { $true } else { [bool]$SubfolderRow['Enabled'] }
        $SubfolderSensitive = if (-not $SubfolderRow.ContainsKey('Sensitive') -or $null -eq $SubfolderRow['Sensitive']) { $false } else { [bool]$SubfolderRow['Sensitive'] }

        $AccessRead = @()
        $AccessModify = @()
        $AccessTraverse = @()
        if ($SubfolderRow.ContainsKey('Access') -and $SubfolderRow['Access']) {
            $Access = $SubfolderRow['Access']
            if ($Access.ContainsKey('Read')) {
                $AccessRead = @($Access['Read'])
            }
            if ($Access.ContainsKey('Modify')) {
                $AccessModify = @($Access['Modify'])
            }
            if ($Access.ContainsKey('Traverse')) {
                $AccessTraverse = @($Access['Traverse'])
            }
        }

        $Subfolders.Add([pscustomobject]@{
            Name      = $SubfolderName
            Enabled   = $SubfolderEnabled
            Sensitive = $SubfolderSensitive
            Access    = [pscustomobject]@{
                Read     = @($AccessRead)
                Modify   = @($AccessModify)
                Traverse = @($AccessTraverse)
            }
        }) | Out-Null
    }

    $ContractorCompanies = New-Object 'System.Collections.Generic.List[object]'
    $ContractorCompanyRows = @()
    if ($ProgramRow.ContainsKey('ContractorCompanies') -and $null -ne $ProgramRow['ContractorCompanies']) {
        $ContractorCompanyRows = @($ProgramRow['ContractorCompanies'])
    }

    foreach ($CompanyRow in $ContractorCompanyRows) {
        if (-not $CompanyRow) {
            continue
        }

        $CompanyName = [string]$CompanyRow['Company']
        if ([string]::IsNullOrWhiteSpace($CompanyName)) {
            throw "Program '$($ProgramRow['Name'])' has a ContractorCompanies entry missing Company."
        }

        $ContractorCompanies.Add([pscustomobject]@{
            Company = $CompanyName
        }) | Out-Null
    }

    return [pscustomobject]@{
        Name               = [string]$ProgramRow['Name']
        Path               = [string]$PathPart
        Enabled            = $Enabled
        Subfolders         = $Subfolders.ToArray()
        ContractorCompanies = $ContractorCompanies.ToArray()
    }
}

