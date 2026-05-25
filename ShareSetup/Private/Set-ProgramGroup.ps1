function Set-ProgramGroup {
    <#
    .SYNOPSIS
    Orchestrates per-program AD group creation and post-creation wiring.

    .DESCRIPTION
    Creates or resolves Read/Modify/Users/Owner groups, applies optional
    descriptions, configures nesting, ManagedBy values, and manager membership rights.

    .NOTES
    Name       : Set-ProgramGroup
    Author     : Darren Hollinrake
    Version    : 1.0
    DateCreated: 2026-05-19
    DateUpdated:
    #>
    [CmdletBinding(SupportsShouldProcess = $true)]
    param(
        [Parameter(Mandatory)]
        [string]$ProgramName,

        [Parameter(Mandatory)]
        [hashtable]$Settings,

        [Parameter(Mandatory)]
        [ValidateSet('Basic', 'Advanced')]
        [string]$ConfigurationType,

        [Parameter(Mandatory)]
        [pscustomobject]$Program,

        [Parameter(Mandatory)]
        [Guid]$MemberAttributeGuid
    )

    $Template = $Settings.NameTemplate
    $Scope = $Settings.GroupScope
    $Category = $Settings.GroupCategory
    $SearchBase = $Settings.SearchBase
    $DescriptionTemplate = $null
    if ($Settings.ContainsKey('DescriptionTemplate')) {
        $DescriptionTemplate = $Settings.DescriptionTemplate
    }

    $Names = [ordered]@{
        Read = [string]::Format($Template.Read, $ProgramName)
        Modify = [string]::Format($Template.Modify, $ProgramName)
        Users = [string]::Format($Template.Users, $ProgramName)
        Owner = [string]::Format($Template.Owner, $ProgramName)
    }

    $Descriptions = [ordered]@{
        Read = ''
        Modify = ''
        Users = ''
        Owner = ''
    }
    if ($DescriptionTemplate) {
        foreach ($k in @($Descriptions.Keys)) {
            $TemplateDescription = $DescriptionTemplate[$k]
            if (-not [string]::IsNullOrWhiteSpace([string]$TemplateDescription)) {
                $Descriptions[$k] = [string]::Format([string]$TemplateDescription, $ProgramName)
            }
        }
    }

    $Groups = [ordered]@{}
    foreach ($k in $Names.Keys) {
        $Groups[$k] = New-AdGroupIfMissing -GroupName $Names[$k] -Scope $Scope -Category $Category -SearchBase $SearchBase -Description $Descriptions[$k]
    }

    $MissingKeys = @()
    foreach ($Key in @($Groups.Keys)) {
        if ($Groups[$Key] -isnot [Microsoft.ActiveDirectory.Management.ADGroup]) {
            $MissingKeys += [string]$Key
        }
    }

    # Under -WhatIf, groups that would be created in this run are not present as ADGroup objects.
    # Emit WhatIf previews for the dependent operations and return without executing them.
    if ($MissingKeys.Count -gt 0 -and $WhatIfPreference) {
        $null = $PSCmdlet.ShouldProcess($Names.Modify, "Add member $($Names.Users)")
        $null = $PSCmdlet.ShouldProcess($Names.Read, "Set ManagedBy to $($Names.Owner)")
        $null = $PSCmdlet.ShouldProcess($Names.Modify, "Set ManagedBy to $($Names.Owner)")
        $null = $PSCmdlet.ShouldProcess($Names.Users, "Set ManagedBy to $($Names.Owner)")
        $null = $PSCmdlet.ShouldProcess($Names.Users, "Grant manager membership-update right to $($Names.Owner)")

        Write-RunLog -Level INFO -Action 'GroupPostStepWhatIf' -Target $ProgramName -Message ('WhatIf mode: skipped post-creation group configuration because groups are not created during simulation: ' + ($MissingKeys -join ', '))
        return $Groups
    }

    if ($MissingKeys.Count -gt 0) {
        throw ('Group objects not available for post-creation configuration: ' + ($MissingKeys -join ', '))
    }

    if ($PSCmdlet.ShouldProcess($Groups.Modify.Name, "Add member $($Groups.Users.Name)")) {
        Add-AdGroupMemberIfMissing -ParentGroup $Groups.Modify -ChildGroup $Groups.Users -WhatIf:$false -Confirm:$false
    }

    if ($PSCmdlet.ShouldProcess($Groups.Read.Name, "Set ManagedBy to $($Groups.Owner.Name)")) {
        Set-ManagedBy -TargetGroup $Groups.Read -OwnerGroup $Groups.Owner -WhatIf:$false -Confirm:$false
    }

    if ($PSCmdlet.ShouldProcess($Groups.Modify.Name, "Set ManagedBy to $($Groups.Owner.Name)")) {
        Set-ManagedBy -TargetGroup $Groups.Modify -OwnerGroup $Groups.Owner -WhatIf:$false -Confirm:$false
    }

    if ($PSCmdlet.ShouldProcess($Groups.Users.Name, "Set ManagedBy to $($Groups.Owner.Name)")) {
        Set-ManagedBy -TargetGroup $Groups.Users -OwnerGroup $Groups.Owner -WhatIf:$false -Confirm:$false
    }

    if ($PSCmdlet.ShouldProcess($Groups.Users.Name, "Grant manager membership-update right to $($Groups.Owner.Name)")) {
        Enable-ManagedByMembershipUpdate -TargetGroup $Groups.Users -ManagerGroup $Groups.Owner -MemberAttributeGuid $MemberAttributeGuid -WhatIf:$false -Confirm:$false
    }

    if ($ConfigurationType -eq 'Advanced') {
        $ContractorsTemplate = '{0} Contractors'
        if ($Template.ContainsKey('ContractorsRole') -and -not [string]::IsNullOrWhiteSpace([string]$Template.ContractorsRole)) {
            $ContractorsTemplate = [string]$Template.ContractorsRole
        }

        $ContractorCompanyTemplate = '{0} Contractors - {1}'
        if ($Template.ContainsKey('ContractorCompanyRole') -and -not [string]::IsNullOrWhiteSpace([string]$Template.ContractorCompanyRole)) {
            $ContractorCompanyTemplate = [string]$Template.ContractorCompanyRole
        }

        $SubfolderReadTemplate = 'ACL_{0}_{1}_Read'
        if ($Template.ContainsKey('SubfolderRead') -and -not [string]::IsNullOrWhiteSpace([string]$Template.SubfolderRead)) {
            $SubfolderReadTemplate = [string]$Template.SubfolderRead
        }

        $SubfolderModifyTemplate = 'ACL_{0}_{1}_Modify'
        if ($Template.ContainsKey('SubfolderModify') -and -not [string]::IsNullOrWhiteSpace([string]$Template.SubfolderModify)) {
            $SubfolderModifyTemplate = [string]$Template.SubfolderModify
        }

        $SubfolderTraverseTemplate = 'ACL_{0}_{1}_Traverse'
        if ($Template.ContainsKey('SubfolderTraverse') -and -not [string]::IsNullOrWhiteSpace([string]$Template.SubfolderTraverse)) {
            $SubfolderTraverseTemplate = [string]$Template.SubfolderTraverse
        }

        $ContractorsGroupName = [string]::Format($ContractorsTemplate, $ProgramName)
        $ContractorsGroup = New-AdGroupIfMissing -GroupName $ContractorsGroupName -Scope $Scope -Category $Category -SearchBase $SearchBase

        foreach ($Company in @($Program.ContractorCompanies)) {
            $CompanyRoleName = [string]::Format($ContractorCompanyTemplate, $ProgramName, $Company.Company)
            $CompanyRoleGroup = New-AdGroupIfMissing -GroupName $CompanyRoleName -Scope $Scope -Category $Category -SearchBase $SearchBase

            if (
                $ContractorsGroup -is [Microsoft.ActiveDirectory.Management.ADGroup] -and
                $CompanyRoleGroup -is [Microsoft.ActiveDirectory.Management.ADGroup] -and
                $PSCmdlet.ShouldProcess($ContractorsGroup.Name, "Add member $($CompanyRoleGroup.Name)")
            ) {
                Add-AdGroupMemberIfMissing -ParentGroup $ContractorsGroup -ChildGroup $CompanyRoleGroup -WhatIf:$false -Confirm:$false
            }
        }

        foreach ($Subfolder in @($Program.Subfolders)) {
            if (-not $Subfolder.Enabled) {
                continue
            }

            $SubfolderReadName = [string]::Format($SubfolderReadTemplate, $ProgramName, $Subfolder.Name)
            $SubfolderModifyName = [string]::Format($SubfolderModifyTemplate, $ProgramName, $Subfolder.Name)
            $SubfolderTraverseName = [string]::Format($SubfolderTraverseTemplate, $ProgramName, $Subfolder.Name)

            $null = New-AdGroupIfMissing -GroupName $SubfolderReadName -Scope $Scope -Category $Category -SearchBase $SearchBase
            $null = New-AdGroupIfMissing -GroupName $SubfolderModifyName -Scope $Scope -Category $Category -SearchBase $SearchBase
            $null = New-AdGroupIfMissing -GroupName $SubfolderTraverseName -Scope $Scope -Category $Category -SearchBase $SearchBase

            Write-RunLog -Level INFO -Action 'SubfolderGroupScaffold' -Target $ProgramName -Message "Advanced config: verified subfolder entitlement groups '$SubfolderReadName', '$SubfolderModifyName', and '$SubfolderTraverseName'."
        }
    }

    return $Groups
}

