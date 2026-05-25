function Remove-UnmanagedAllowRule {
    <#
    .SYNOPSIS
    Removes unmanaged explicit Allow ACL rules from a target path.

    .DESCRIPTION
    Keeps preserved identities and managed SID entries, snapshots before changes,
    and applies removals idempotently with ShouldProcess support.

    .NOTES
    Name       : Remove-UnmanagedAllowRule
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
        [System.Collections.Generic.HashSet[string]]$ManagedSidSet,

        [Parameter(Mandatory)]
        [System.Collections.Generic.HashSet[string]]$PreserveIdentitySet
    )

    $Acl = Get-Acl -LiteralPath $Path
    $Changed = $false

    foreach ($Entry in @($Acl.Access)) {
        if ($Entry.AccessControlType -ne [System.Security.AccessControl.AccessControlType]::Allow) {
            continue
        }

        if ($Entry.IsInherited) {
            continue
        }

        $Identity = $Entry.IdentityReference.Value
        if ($PreserveIdentitySet.Contains($Identity)) {
            continue
        }

        $Sid = Resolve-IdentityToSid -Identity $Identity
        if ($Sid -and $ManagedSidSet.Contains($Sid)) {
            continue
        }

        Save-AclSnapshot -Path $Path -SnapshotName ("PreRemove-{0}" -f ($Path -replace '[:\\/ ]', '_'))

        if ($PSCmdlet.ShouldProcess($Path, "Remove ACL rule $Identity -> $($Entry.FileSystemRights)")) {
            [void]$Acl.RemoveAccessRuleSpecific($Entry)
            $Changed = $true
            Write-RunLog -Level INFO -Action 'RemoveAclRule' -Target $Path -Message "Removed ACL rule: $Identity / $($Entry.FileSystemRights)"
        }
    }

    if ($Changed) {
        Set-Acl -LiteralPath $Path -AclObject $Acl
    }
}

