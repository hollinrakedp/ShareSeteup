function Test-AclContainsRule {
    <#
    .SYNOPSIS
    Tests whether an ACL already contains a matching file-system access rule.

    .NOTES
    Name       : Test-AclContainsRule
    Author     : Darren Hollinrake
    Version    : 1.0
    DateCreated: 2026-05-19
    DateUpdated:
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [System.Security.AccessControl.DirectorySecurity]$Acl,

        [Parameter(Mandatory)]
        [System.Security.AccessControl.FileSystemAccessRule]$Rule
    )

    foreach ($Existing in $Acl.Access) {
        if (
            $Existing.IdentityReference.Value -ieq $Rule.IdentityReference.Value -and
            $Existing.AccessControlType -eq $Rule.AccessControlType -and
            $Existing.FileSystemRights -eq $Rule.FileSystemRights -and
            $Existing.InheritanceFlags -eq $Rule.InheritanceFlags -and
            $Existing.PropagationFlags -eq $Rule.PropagationFlags
        ) {
            return $true
        }
    }

    return $false
}

