function Enable-ManagedByMembershipUpdate {
    <#
    .SYNOPSIS
    Grants manager update-membership rights on a target AD group.

    .DESCRIPTION
    Ensures a WriteProperty ACE exists for the member attribute GUID on the target
    group ACL for the manager group SID.

    .NOTES
    Name       : Enable-ManagedByMembershipUpdate
    Author     : Darren Hollinrake
    Version    : 1.0
    DateCreated: 2026-05-19
    DateUpdated:
    #>
    [CmdletBinding(SupportsShouldProcess = $true)]
    param(
        [Parameter(Mandatory)]
        [Microsoft.ActiveDirectory.Management.ADGroup]$TargetGroup,

        [Parameter(Mandatory)]
        [Microsoft.ActiveDirectory.Management.ADGroup]$ManagerGroup,

        [Parameter(Mandatory)]
        [Guid]$MemberAttributeGuid
    )

    $AclPath = "AD:$($TargetGroup.DistinguishedName)"
    $Acl = Get-Acl -Path $AclPath

    $MgrSid = [System.Security.Principal.SecurityIdentifier]$ManagerGroup.SID.Value
    $Identity = [System.Security.Principal.SecurityIdentifier]$MgrSid

    $Rule = [System.DirectoryServices.ActiveDirectoryAccessRule]::new(
        $Identity,
        [System.DirectoryServices.ActiveDirectoryRights]::WriteProperty,
        [System.Security.AccessControl.AccessControlType]::Allow,
        $MemberAttributeGuid,
        [System.DirectoryServices.ActiveDirectorySecurityInheritance]::None
    )

    $Exists = $false
    foreach ($r in $Acl.Access) {
        if (
            $r.IdentityReference.Value -eq $Identity.Value -and
            ($r.ActiveDirectoryRights -band [System.DirectoryServices.ActiveDirectoryRights]::WriteProperty) -ne 0 -and
            $r.ObjectType -eq $MemberAttributeGuid -and
            $r.AccessControlType -eq [System.Security.AccessControl.AccessControlType]::Allow
        ) {
            $Exists = $true
            break
        }
    }

    if (-not $Exists) {
        if ($PSCmdlet.ShouldProcess($TargetGroup.Name, "Grant manager membership-update right to $($ManagerGroup.Name)")) {
            $Acl.AddAccessRule($Rule)
            Set-Acl -Path $AclPath -AclObject $Acl
            Write-RunLog -Level INFO -Action 'EnableManagerMembershipUpdate' -Target $TargetGroup.Name -Message "Granted manager update-membership right to $($ManagerGroup.Name)."
        }
    }
    else {
        Write-RunLog -Level INFO -Action 'ManagerMembershipNoChange' -Target $TargetGroup.Name -Message "Manager membership-update permission already set for '$($ManagerGroup.Name)' on '$($TargetGroup.Name)'."
    }
}

