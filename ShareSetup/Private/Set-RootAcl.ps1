function Set-RootAcl {
    <#
    .SYNOPSIS
    Applies root-folder ACL baseline and optional enforce cleanup.

    .DESCRIPTION
    Breaks inheritance at root when needed, adds required Domain Users/Admin rules,
    and optionally removes unmanaged explicit Allow entries.

    .NOTES
    Name       : Set-RootAcl
    Author     : Darren Hollinrake
    Version    : 1.0
    DateCreated: 2026-05-19
    DateUpdated:
    #>
    [CmdletBinding(SupportsShouldProcess = $true)]
    param(
        [Parameter(Mandatory)]
        [string]$RootPath,

        [Parameter(Mandatory)]
        [string]$DomainNetBIOSName,

        [Parameter(Mandatory)]
        [string]$AdminGroupName,

        [Parameter(Mandatory)]
        [string]$DomainUsersIdentity,

        [Parameter(Mandatory)]
        [System.Collections.Generic.HashSet[string]]$ManagedSidSet,

        [Parameter(Mandatory)]
        [System.Collections.Generic.HashSet[string]]$PreserveIdentitySet,

        [Parameter(Mandatory)]
        [bool]$Enforce
    )

    if (-not (Test-Path -LiteralPath $RootPath -PathType Container)) {
        $null = $PSCmdlet.ShouldProcess($RootPath, 'Configure root ACL')
        return
    }

    $Acl = Get-Acl -LiteralPath $RootPath
    if (-not $Acl.AreAccessRulesProtected) {
        Save-AclSnapshot -Path $RootPath -SnapshotName ("PreBreakInheritance-{0}" -f ($RootPath -replace '[:\\/ ]', '_'))

        if ($PSCmdlet.ShouldProcess($RootPath, 'Break ACL inheritance and copy inherited ACLs')) {
            $Acl.SetAccessRuleProtection($true, $true)
            Set-Acl -LiteralPath $RootPath -AclObject $Acl
            Write-RunLog -Level INFO -Action 'BreakInheritance' -Target $RootPath -Message 'Broke ACL inheritance and copied inherited ACEs.'
        }
    }

    $DomainUsersRuleParams = @{
        Identity         = $DomainUsersIdentity
        Rights           = [System.Security.AccessControl.FileSystemRights]::ReadAndExecute
        InheritanceFlags = [System.Security.AccessControl.InheritanceFlags]::None
        PropagationFlags = [System.Security.AccessControl.PropagationFlags]::None
    }
    $DomainUsersRule = New-AccessRule @DomainUsersRuleParams

    Add-AclRuleIfMissing -Path $RootPath -Rule $DomainUsersRule

    $AdminIdentity = '{0}\{1}' -f $DomainNetBIOSName, $AdminGroupName
    $AdminRuleParams = @{
        Identity         = $AdminIdentity
        Rights           = [System.Security.AccessControl.FileSystemRights]::FullControl
        InheritanceFlags = [System.Security.AccessControl.InheritanceFlags]::ContainerInherit -bor [System.Security.AccessControl.InheritanceFlags]::ObjectInherit
        PropagationFlags = [System.Security.AccessControl.PropagationFlags]::None
    }
    $AdminRule = New-AccessRule @AdminRuleParams

    Add-AclRuleIfMissing -Path $RootPath -Rule $AdminRule

    if ($Enforce) {
        Remove-UnmanagedAllowRule -Path $RootPath -ManagedSidSet $ManagedSidSet -PreserveIdentitySet $PreserveIdentitySet
    }
}

