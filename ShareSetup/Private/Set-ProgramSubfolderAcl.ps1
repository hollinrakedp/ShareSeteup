function Set-ProgramSubfolderAcl {
    <#
    .SYNOPSIS
    Applies advanced subfolder ACL policy including sensitive handling and traverse rules.

    .DESCRIPTION
    Configures inheritance behavior for subfolders, adds configured Read/Modify ACEs to the
    subfolder, adds traverse ACEs on the program folder, and optionally enforces unmanaged
    ACL cleanup using managed SID sets.

    .NOTES
    Name       : Set-ProgramSubfolderAcl
    Author     : Darren Hollinrake
    Version    : 1.0
    DateCreated: 2026-05-24
    DateUpdated:

    #>
    [CmdletBinding(SupportsShouldProcess = $true)]
    param(
        [Parameter(Mandatory)]
        [string]$ProgramPath,

        [Parameter(Mandatory)]
        [string]$SubfolderPath,

        [Parameter(Mandatory)]
        [string]$AdminIdentity,

        [Parameter(Mandatory)]
        [bool]$Sensitive,

        [Parameter(Mandatory)]
        [string[]]$ReadIdentities,

        [Parameter(Mandatory)]
        [string[]]$ModifyIdentities,

        [Parameter(Mandatory)]
        [string[]]$TraverseIdentities,

        [Parameter(Mandatory)]
        [System.Collections.Generic.HashSet[string]]$ManagedSidSet,

        [Parameter(Mandatory)]
        [System.Collections.Generic.HashSet[string]]$PreserveIdentitySet,

        [Parameter(Mandatory)]
        [bool]$Enforce
    )

    if (-not (Test-Path -LiteralPath $SubfolderPath -PathType Container)) {
        $null = $PSCmdlet.ShouldProcess($SubfolderPath, 'Configure advanced subfolder ACL')
        return
    }

    $SubfolderAcl = Get-Acl -LiteralPath $SubfolderPath
    $SubfolderName = Split-Path -Path $SubfolderPath -Leaf
    $ProgramName = Split-Path -Path $ProgramPath -Leaf

    if ($Sensitive -and -not $SubfolderAcl.AreAccessRulesProtected) {
        Save-AclSnapshot -Path $SubfolderPath -SnapshotName ("PreBreakInheritance-{0}" -f ($SubfolderPath -replace '[:\\/ ]', '_'))

        if ($PSCmdlet.ShouldProcess($SubfolderPath, 'Break ACL inheritance for sensitive subfolder')) {
            $SubfolderAcl.SetAccessRuleProtection($true, $false)
            Set-Acl -LiteralPath $SubfolderPath -AclObject $SubfolderAcl
            Write-RunLog -Level INFO -Action 'BreakInheritance' -Target $SubfolderPath -Message 'Sensitive subfolder: broke ACL inheritance without copying inherited ACEs.'
        }
    }
    elseif ((-not $Sensitive) -and $SubfolderAcl.AreAccessRulesProtected) {
        Save-AclSnapshot -Path $SubfolderPath -SnapshotName ("PreEnableInheritance-{0}" -f ($SubfolderPath -replace '[:\\/ ]', '_'))

        if ($PSCmdlet.ShouldProcess($SubfolderPath, 'Enable ACL inheritance for non-sensitive subfolder')) {
            $SubfolderAcl.SetAccessRuleProtection($false, $true)
            Set-Acl -LiteralPath $SubfolderPath -AclObject $SubfolderAcl
            Write-RunLog -Level INFO -Action 'EnableInheritance' -Target $SubfolderPath -Message 'Non-sensitive subfolder: enabled ACL inheritance.'
        }
    }

    if ($Sensitive) {
        # Sensitive folders break inheritance without copying; restore required baseline principals explicitly.
        $BaselineRuleDefinitions = @(
            @{
                Identity = $AdminIdentity
                InheritanceFlags = [System.Security.AccessControl.InheritanceFlags]::ContainerInherit -bor [System.Security.AccessControl.InheritanceFlags]::ObjectInherit
                PropagationFlags = [System.Security.AccessControl.PropagationFlags]::None
            },
            @{
                Identity = 'NT AUTHORITY\SYSTEM'
                InheritanceFlags = [System.Security.AccessControl.InheritanceFlags]::ContainerInherit -bor [System.Security.AccessControl.InheritanceFlags]::ObjectInherit
                PropagationFlags = [System.Security.AccessControl.PropagationFlags]::None
            },
            @{
                Identity = 'BUILTIN\Administrators'
                InheritanceFlags = [System.Security.AccessControl.InheritanceFlags]::ContainerInherit -bor [System.Security.AccessControl.InheritanceFlags]::ObjectInherit
                PropagationFlags = [System.Security.AccessControl.PropagationFlags]::None
            },
            @{
                Identity = 'CREATOR OWNER'
                InheritanceFlags = [System.Security.AccessControl.InheritanceFlags]::ContainerInherit -bor [System.Security.AccessControl.InheritanceFlags]::ObjectInherit
                PropagationFlags = [System.Security.AccessControl.PropagationFlags]::InheritOnly
            }
        )

        foreach ($BaselineRule in $BaselineRuleDefinitions) {
            $BaselineAccessRule = New-AccessRule -Identity $BaselineRule.Identity -Rights ([System.Security.AccessControl.FileSystemRights]::FullControl) -InheritanceFlags $BaselineRule.InheritanceFlags -PropagationFlags $BaselineRule.PropagationFlags
            if ($BaselineAccessRule) {
                Add-AclRuleIfMissing -Path $SubfolderPath -Rule $BaselineAccessRule
            }
        }
    }

    foreach ($ReadIdentity in @($ReadIdentities)) {
        if ([string]::IsNullOrWhiteSpace($ReadIdentity)) {
            continue
        }

        $ReadRuleParams = @{
            Identity         = $ReadIdentity
            Rights           = [System.Security.AccessControl.FileSystemRights]::ReadAndExecute
            InheritanceFlags = [System.Security.AccessControl.InheritanceFlags]::ContainerInherit -bor [System.Security.AccessControl.InheritanceFlags]::ObjectInherit
            PropagationFlags = [System.Security.AccessControl.PropagationFlags]::None
            AllowUnresolvedIdentity = $true
            ResolutionContext = "Program '$ProgramName', subfolder '$SubfolderName', access 'Read'"
        }
        $ReadRule = New-AccessRule @ReadRuleParams
        if ($ReadRule) {
            Add-AclRuleIfMissing -Path $SubfolderPath -Rule $ReadRule
        }
    }

    foreach ($ModifyIdentity in @($ModifyIdentities)) {
        if ([string]::IsNullOrWhiteSpace($ModifyIdentity)) {
            continue
        }

        $ModifyRuleParams = @{
            Identity         = $ModifyIdentity
            Rights           = [System.Security.AccessControl.FileSystemRights]::Modify
            InheritanceFlags = [System.Security.AccessControl.InheritanceFlags]::ContainerInherit -bor [System.Security.AccessControl.InheritanceFlags]::ObjectInherit
            PropagationFlags = [System.Security.AccessControl.PropagationFlags]::None
            AllowUnresolvedIdentity = $true
            ResolutionContext = "Program '$ProgramName', subfolder '$SubfolderName', access 'Modify'"
        }
        $ModifyRule = New-AccessRule @ModifyRuleParams
        if ($ModifyRule) {
            Add-AclRuleIfMissing -Path $SubfolderPath -Rule $ModifyRule
        }
    }

    foreach ($TraverseIdentity in @($TraverseIdentities)) {
        if ([string]::IsNullOrWhiteSpace($TraverseIdentity)) {
            continue
        }

        $TraverseRuleParams = @{
            Identity         = $TraverseIdentity
            Rights           = [System.Security.AccessControl.FileSystemRights]::ReadAndExecute
            InheritanceFlags = [System.Security.AccessControl.InheritanceFlags]::None
            PropagationFlags = [System.Security.AccessControl.PropagationFlags]::None
            AllowUnresolvedIdentity = $true
            ResolutionContext = "Program '$ProgramName', subfolder '$SubfolderName', access 'Traverse'"
        }
        $TraverseRule = New-AccessRule @TraverseRuleParams
        if ($TraverseRule) {
            Add-AclRuleIfMissing -Path $ProgramPath -Rule $TraverseRule
        }
    }

    if ($Enforce) {
        Remove-UnmanagedAllowRule -Path $SubfolderPath -ManagedSidSet $ManagedSidSet -PreserveIdentitySet $PreserveIdentitySet
    }
}
