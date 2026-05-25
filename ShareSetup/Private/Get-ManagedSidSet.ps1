function Get-ManagedSidSet {
    <#
    .SYNOPSIS
    Resolves managed principal names into a case-insensitive SID set.

    .NOTES
    Name       : Get-ManagedSidSet
    Author     : Darren Hollinrake
    Version    : 1.0
    DateCreated: 2026-05-19
    DateUpdated:
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string[]]$ManagedPrincipals,

        [Parameter()]
        [string]$Context = ''
    )

    $Set = New-CaseInsensitiveSet
    if (-not (Get-Variable -Scope Script -Name LoggedUnresolvedManagedPrincipals -ErrorAction SilentlyContinue)) {
        $script:LoggedUnresolvedManagedPrincipals = New-CaseInsensitiveSet
    }

    foreach ($Principal in $ManagedPrincipals) {
        if ([string]::IsNullOrWhiteSpace([string]$Principal)) {
            continue
        }

        $Sid = Resolve-IdentityToSid -Identity $Principal
        if ($Sid) {
            [void]$Set.Add($Sid)
        }
        elseif (-not $script:LoggedUnresolvedManagedPrincipals.Contains($Principal)) {
            [void]$script:LoggedUnresolvedManagedPrincipals.Add($Principal)

            $ContextSuffix = ''
            if (-not [string]::IsNullOrWhiteSpace($Context)) {
                $ContextSuffix = " Context: $Context"
            }

            Write-RunLog -Level WARN -Action 'ResolveSidFailed' -Target $Principal -Message ("Could not resolve SID for managed principal '$Principal'.$ContextSuffix")
        }
    }

    return $Set
}

