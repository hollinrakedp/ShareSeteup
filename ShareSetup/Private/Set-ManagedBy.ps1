function Set-ManagedBy {
    <#
    .SYNOPSIS
    Sets the ManagedBy attribute on an AD group when needed.

    .NOTES
    Name       : Set-ManagedBy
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
        [Microsoft.ActiveDirectory.Management.ADGroup]$OwnerGroup
    )

    $Target = Get-ADGroup -Identity $TargetGroup.DistinguishedName -Properties ManagedBy -ErrorAction Stop
    if ($Target.ManagedBy -ne $OwnerGroup.DistinguishedName) {
        if ($PSCmdlet.ShouldProcess($TargetGroup.Name, "Set ManagedBy to $($OwnerGroup.Name)")) {
            Set-ADGroup -Identity $TargetGroup.DistinguishedName -ManagedBy $OwnerGroup.DistinguishedName -ErrorAction Stop
            Write-RunLog -Level INFO -Action 'SetManagedBy' -Target $TargetGroup.Name -Message "Set ManagedBy to $($OwnerGroup.Name)."
        }
    }
    else {
        Write-RunLog -Level INFO -Action 'ManagedByNoChange' -Target $TargetGroup.Name -Message "ManagedBy already correct for group '$($TargetGroup.Name)' (owner: '$($OwnerGroup.Name)')."
    }
}

