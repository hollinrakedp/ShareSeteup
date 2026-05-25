function Test-AdvancedProgramConfiguration {
    <#
    .SYNOPSIS
    Validates advanced-mode program configuration references.

    .DESCRIPTION
    Performs fail-fast validation of role references in Subfolders[].Access
    and contractor-company consistency before mutating operations begin.

    .NOTES
    Name       : Test-AdvancedProgramConfiguration
    Author     : Darren Hollinrake
    Version    : 1.0
    DateCreated: 2026-05-24
    DateUpdated:

    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Program,

        [Parameter(Mandatory)]
        [hashtable]$Settings,

        [Parameter(Mandatory)]
        [string]$DomainNetBIOSName
    )

    if ([string]::IsNullOrWhiteSpace($DomainNetBIOSName)) {
        throw 'Settings.DomainNetBIOSName is required when ConfigurationType is Advanced.'
    }

    $ContractorCompanyNames = @()
    foreach ($Company in @($Program.ContractorCompanies)) {
        if ($Company -and -not [string]::IsNullOrWhiteSpace([string]$Company.Company)) {
            $ContractorCompanyNames += [string]$Company.Company
        }
    }

    foreach ($Subfolder in @($Program.Subfolders)) {
        if (-not $Subfolder.Enabled) {
            continue
        }

        $ReadReferenceList = @($Subfolder.Access.Read)
        $ModifyReferenceList = @($Subfolder.Access.Modify)
        $TraverseReferenceList = @($Subfolder.Access.Traverse)

        if ($ReadReferenceList.Count -eq 0) {
            $ReadReferenceList = @('Role:Users')
        }
        if ($TraverseReferenceList.Count -eq 0) {
            $TraverseReferenceList = @($ReadReferenceList + $ModifyReferenceList)
        }

        foreach ($Reference in @($ReadReferenceList + $ModifyReferenceList + $TraverseReferenceList)) {
            $null = Resolve-AdvancedPrincipalIdentity -Reference ([string]$Reference) -ProgramName $Program.Name -DomainNetBIOSName $DomainNetBIOSName -NameTemplate $Settings.GroupSettings.NameTemplate -ContractorCompanyNames $ContractorCompanyNames
        }
    }

    return $true
}
