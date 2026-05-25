function Add-AclRuleIfMissing {
    <#
    .SYNOPSIS
    Adds an ACL rule to a path when the matching rule is not already present.

    .DESCRIPTION
    This helper performs an idempotent ACL add operation with optional WhatIf support.
    It snapshots ACL state before changes and writes run-log entries for add/no-change outcomes.

    .NOTES
    Name       : Add-AclRuleIfMissing
    Author     : Darren Hollinrake
    Version    : 1.0
    DateCreated: 2026-05-19
    DateUpdated:
    #>
    [CmdletBinding(SupportsShouldProcess = $true)]
    param(
        [Parameter(Mandatory)]
        [string]$Path,

        [Parameter(Mandatory)]
        [System.Security.AccessControl.FileSystemAccessRule]$Rule
    )

    if (-not (Test-Path -LiteralPath $Path)) {
        $null = $PSCmdlet.ShouldProcess($Path, "Add ACL rule $($Rule.IdentityReference.Value) -> $($Rule.FileSystemRights)")
        return
    }

    $Acl = Get-Acl -LiteralPath $Path
    if (-not (Test-AclContainsRule -Acl $Acl -Rule $Rule)) {
        Save-AclSnapshot -Path $Path -SnapshotName ("PreAdd-{0}" -f ($Path -replace '[:\\/ ]', '_'))

        if ($PSCmdlet.ShouldProcess($Path, "Add ACL rule $($Rule.IdentityReference.Value) -> $($Rule.FileSystemRights)")) {
            [void]$Acl.AddAccessRule($Rule)
            Set-Acl -LiteralPath $Path -AclObject $Acl
            Write-RunLog -Level INFO -Action 'AddAclRule' -Target $Path -Message "Added ACL rule: $($Rule.IdentityReference.Value) / $($Rule.FileSystemRights)"
        }
    }
    else {
        Write-RunLog -Level INFO -Action 'AclNoChange' -Target $Path -Message "ACL rule already present: $($Rule.IdentityReference.Value) / $($Rule.FileSystemRights)"
    }
}

