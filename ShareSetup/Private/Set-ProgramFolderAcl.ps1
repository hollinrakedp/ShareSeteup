function Set-ProgramFolderAcl {
    <#
    .SYNOPSIS
    Applies program-folder ACL inheritance and required access rules.

    .DESCRIPTION
    Ensures inheritance from root is enabled, adds required Read/Modify rules,
    and optionally removes unmanaged explicit Allow rules in enforce mode.

    .NOTES
    Name       : Set-ProgramFolderAcl
    Author     : Darren Hollinrake
    Version    : 1.0
    DateCreated: 2026-05-19
    DateUpdated:
    #>
    [CmdletBinding(SupportsShouldProcess = $true)]
    param(
        [Parameter(Mandatory)]
        [string]$ProgramPath,

        [Parameter(Mandatory)]
        [string]$ReadIdentity,

        [Parameter(Mandatory)]
        [string]$ModifyIdentity,

        [Parameter(Mandatory)]
        [System.Collections.Generic.HashSet[string]]$ManagedSidSet,

        [Parameter(Mandatory)]
        [System.Collections.Generic.HashSet[string]]$PreserveIdentitySet,

        [Parameter(Mandatory)]
        [bool]$Enforce
    )

    if (-not (Test-Path -LiteralPath $ProgramPath -PathType Container)) {
        $null = $PSCmdlet.ShouldProcess($ProgramPath, 'Configure program folder ACL')
        return
    }

    $Acl = Get-Acl -LiteralPath $ProgramPath
    if ($Acl.AreAccessRulesProtected) {
        Save-AclSnapshot -Path $ProgramPath -SnapshotName ("PreEnableInheritance-{0}" -f ($ProgramPath -replace '[:\\/ ]', '_'))

        if ($PSCmdlet.ShouldProcess($ProgramPath, 'Enable ACL inheritance from root')) {
            $Acl.SetAccessRuleProtection($false, $true)
            Set-Acl -LiteralPath $ProgramPath -AclObject $acl
            Write-RunLog -Level INFO -Action 'EnableInheritance' -Target $ProgramPath -Message 'Enabled ACL inheritance from root.'
        }
    }

    $ReadRuleParams = @{
        Identity         = $ReadIdentity
        Rights           = [System.Security.AccessControl.FileSystemRights]::ReadAndExecute
        InheritanceFlags = [System.Security.AccessControl.InheritanceFlags]::ContainerInherit -bor [System.Security.AccessControl.InheritanceFlags]::ObjectInherit
        PropagationFlags = [System.Security.AccessControl.PropagationFlags]::None
    }
    $ReadRule = New-AccessRule @ReadRuleParams

    $ModifyRuleParams = @{
        Identity         = $ModifyIdentity
        Rights           = [System.Security.AccessControl.FileSystemRights]::Modify
        InheritanceFlags = [System.Security.AccessControl.InheritanceFlags]::ContainerInherit -bor [System.Security.AccessControl.InheritanceFlags]::ObjectInherit
        PropagationFlags = [System.Security.AccessControl.PropagationFlags]::None
    }
    $ModifyRule = New-AccessRule @ModifyRuleParams

    Add-AclRuleIfMissing -Path $ProgramPath -Rule $ReadRule
    Add-AclRuleIfMissing -Path $ProgramPath -Rule $ModifyRule

    if ($Enforce) {
        Remove-UnmanagedAllowRule -Path $ProgramPath -ManagedSidSet $ManagedSidSet -PreserveIdentitySet $PreserveIdentitySet
    }
}

