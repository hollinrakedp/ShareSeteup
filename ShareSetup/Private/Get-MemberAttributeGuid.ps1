function Get-MemberAttributeGuid {
    <#
    .SYNOPSIS
    Retrieves the AD schema GUID for the member attribute.

    .NOTES
    Name       : Get-MemberAttributeGuid
    Author     : Darren Hollinrake
    Version    : 1.0
    DateCreated: 2026-05-19
    DateUpdated:
    #>
    [CmdletBinding()]
    param()

    $RootDse = Get-ADRootDSE -ErrorAction Stop
    $SchemaNc = $RootDse.schemaNamingContext

    $MemberAttr = Get-ADObject -SearchBase $SchemaNc -LDAPFilter '(lDAPDisplayName=member)' -Properties schemaIDGUID -ErrorAction Stop
    return [Guid]$MemberAttr.schemaIDGUID
}

