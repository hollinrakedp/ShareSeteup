function Get-RequiredModule {
    <#
    .SYNOPSIS
    Imports required PowerShell modules for requested feature areas.

    .NOTES
    Name       : Get-RequiredModule
    Author     : Darren Hollinrake
    Version    : 1.0
    DateCreated: 2026-05-19
    DateUpdated:
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [bool]$NeedsAd,

        [Parameter(Mandatory)]
        [bool]$NeedsSmb
    )

    if ($NeedsAd) {
        Import-Module ActiveDirectory -ErrorAction Stop
        Write-RunLog -Level INFO -Action 'ImportModule' -Message 'Imported ActiveDirectory module.'
    }

    if ($NeedsSmb) {
        Import-Module SmbShare -ErrorAction Stop
        Write-RunLog -Level INFO -Action 'ImportModule' -Message 'Imported SmbShare module.'
    }
}

