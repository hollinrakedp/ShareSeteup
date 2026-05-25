function Test-ExpectedAclPrincipal {
    <#
    .SYNOPSIS
    Tests whether a rule set contains an expected allow principal/right pair.

    .NOTES
    Name       : Test-ExpectedAclPrincipal
    Author     : Darren Hollinrake
    Version    : 1.0
    DateCreated: 2026-05-19
    DateUpdated:
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [object[]]$Rules,

        [Parameter(Mandatory)]
        [string]$Identity,

        [Parameter(Mandatory)]
        [string]$ExpectedRight
    )

    foreach ($Rule in $Rules) {
        if ($Rule.IdentityReference -and $Rule.IdentityReference.Value -ieq $Identity -and $Rule.AccessControlType -eq 'Allow') {
            if ($Rule.FileSystemRights.ToString().Contains($ExpectedRight)) {
                return $true
            }
        }
    }

    return $false
}
