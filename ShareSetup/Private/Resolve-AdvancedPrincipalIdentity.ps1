function Resolve-AdvancedPrincipalIdentity {
    <#
    .SYNOPSIS
    Resolves advanced access references into concrete domain identities.

    .DESCRIPTION
    Supports role references such as Role:Users, Role:Owner, Role:Contractors,
    and Role:ContractorCompany:<Company>, as well as explicit identity strings.

    .NOTES
    Name       : Resolve-AdvancedPrincipalIdentity
    Author     : Darren Hollinrake
    Version    : 1.0
    DateCreated: 2026-05-24
    DateUpdated:

    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Reference,

        [Parameter(Mandatory)]
        [string]$ProgramName,

        [Parameter(Mandatory)]
        [string]$DomainNetBIOSName,

        [Parameter(Mandatory)]
        [hashtable]$NameTemplate,

        [Parameter()]
        [string[]]$ContractorCompanyNames = @()
    )

    if ([string]::IsNullOrWhiteSpace($Reference)) {
        throw 'Advanced access reference cannot be null or empty.'
    }

    if ([string]::IsNullOrWhiteSpace($ProgramName)) {
        throw 'ProgramName is required to resolve advanced access references.'
    }

    if ([string]::IsNullOrWhiteSpace($DomainNetBIOSName)) {
        throw 'DomainNetBIOSName is required to resolve advanced access references.'
    }

    if (-not $NameTemplate.ContainsKey('Users') -or [string]::IsNullOrWhiteSpace([string]$NameTemplate.Users)) {
        throw "GroupSettings.NameTemplate.Users is required to resolve reference '$Reference'."
    }
    if (-not $NameTemplate.ContainsKey('Owner') -or [string]::IsNullOrWhiteSpace([string]$NameTemplate.Owner)) {
        throw "GroupSettings.NameTemplate.Owner is required to resolve reference '$Reference'."
    }

    $ContractorsTemplate = '{0} Contractors'
    if ($NameTemplate.ContainsKey('ContractorsRole') -and -not [string]::IsNullOrWhiteSpace([string]$NameTemplate.ContractorsRole)) {
        $ContractorsTemplate = [string]$NameTemplate.ContractorsRole
    }

    $ContractorCompanyTemplate = '{0} Contractors - {1}'
    if ($NameTemplate.ContainsKey('ContractorCompanyRole') -and -not [string]::IsNullOrWhiteSpace([string]$NameTemplate.ContractorCompanyRole)) {
        $ContractorCompanyTemplate = [string]$NameTemplate.ContractorCompanyRole
    }

    if ($Reference -like 'Role:*') {
        if ($Reference -eq 'Role:Users') {
            return ('{0}\{1}' -f $DomainNetBIOSName, [string]::Format([string]$NameTemplate.Users, $ProgramName))
        }
        if ($Reference -eq 'Role:Owner') {
            return ('{0}\{1}' -f $DomainNetBIOSName, [string]::Format([string]$NameTemplate.Owner, $ProgramName))
        }
        if ($Reference -eq 'Role:Contractors') {
            return ('{0}\{1}' -f $DomainNetBIOSName, [string]::Format($ContractorsTemplate, $ProgramName))
        }
        if ($Reference -like 'Role:ContractorCompany:*') {
            $CompanyName = $Reference.Substring('Role:ContractorCompany:'.Length)
            if ([string]::IsNullOrWhiteSpace($CompanyName)) {
                throw "Invalid role reference '$Reference'. Company name is required."
            }

            if ($ContractorCompanyNames.Count -gt 0) {
                $KnownCompanySet = New-CaseInsensitiveSet
                foreach ($KnownCompanyName in $ContractorCompanyNames) {
                    if (-not [string]::IsNullOrWhiteSpace($KnownCompanyName)) {
                        [void]$KnownCompanySet.Add([string]$KnownCompanyName)
                    }
                }

                if (-not $KnownCompanySet.Contains($CompanyName)) {
                    throw "Role reference '$Reference' uses contractor company '$CompanyName' that is not defined in Programs[].ContractorCompanies."
                }
            }

            return ('{0}\{1}' -f $DomainNetBIOSName, [string]::Format($ContractorCompanyTemplate, $ProgramName, $CompanyName))
        }

        throw "Unsupported role reference '$Reference'."
    }

    if ($Reference -like '*\*') {
        return $Reference
    }

    return ('{0}\{1}' -f $DomainNetBIOSName, $Reference)
}
