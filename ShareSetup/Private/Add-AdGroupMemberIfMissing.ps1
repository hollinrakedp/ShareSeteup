function Add-AdGroupMemberIfMissing {
    <#
    .SYNOPSIS
    Adds a child AD group to a parent AD group when membership is missing.

    .DESCRIPTION
    Performs an idempotent membership check and only adds the member group when required.

    .NOTES
    Name       : Add-AdGroupMemberIfMissing
    Author     : Darren Hollinrake
    Version    : 1.0
    DateCreated: 2026-05-19
    DateUpdated:
    #>
    [CmdletBinding(SupportsShouldProcess = $true)]
    param(
        [Parameter(Mandatory)]
        [Microsoft.ActiveDirectory.Management.ADGroup]$ParentGroup,

        [Parameter(Mandatory)]
        [Microsoft.ActiveDirectory.Management.ADGroup]$ChildGroup
    )

    $IsMember = Get-ADGroupMember -Identity $ParentGroup.DistinguishedName -Recursive:$false -ErrorAction Stop |
        Where-Object { $_.DistinguishedName -eq $ChildGroup.DistinguishedName }

    if (-not $IsMember) {
        if ($PSCmdlet.ShouldProcess($ParentGroup.Name, "Add member $($ChildGroup.Name)")) {
            Add-ADGroupMember -Identity $ParentGroup.DistinguishedName -Members $ChildGroup.DistinguishedName -ErrorAction Stop
            Write-RunLog -Level INFO -Action 'AddGroupMember' -Target $ParentGroup.Name -Message "Added member group $($ChildGroup.Name)."
        }
    }
    else {
        Write-RunLog -Level INFO -Action 'MemberNoChange' -Target $ParentGroup.Name -Message "Group $($ChildGroup.Name) already a member."
    }
}

