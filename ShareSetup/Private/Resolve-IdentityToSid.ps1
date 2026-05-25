function Resolve-IdentityToSid {
    <#
    .SYNOPSIS
    Resolves an account identity string to a SID value.

    .DESCRIPTION
    Uses NTAccount translation first, then falls back to ADSI CN lookup to handle
    cases where CN and sAMAccountName differ.

    .NOTES
    Name       : Resolve-IdentityToSid
    Author     : Darren Hollinrake
    Version    : 1.0
    DateCreated: 2026-05-19
    DateUpdated:
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Identity
    )

    # Fast path: standard NTAccount translation (works when Identity matches sAMAccountName).
    try {
        $NtAccount = [System.Security.Principal.NTAccount]$Identity
        return $NtAccount.Translate([System.Security.Principal.SecurityIdentifier]).Value
    }
    catch {
        # Fall through to AD lookup.
    }

    # Slow path: NTAccount translation failed, likely because the group was created with a
    # truncated sAMAccountName that differs from its CN. Strip the domain prefix and search
    # by CN via ADSI — no AD module required.
    try {
        $Name = if ($Identity -match '^[^\\]+\\(.+)$') { $Matches[1] } else { $Identity }
        $EscapedName = $Name -replace '\\', '\5c' -replace '\*', '\2a' -replace '\(', '\28' -replace '\)', '\29'
        $Searcher = [ADSISearcher]"(&(objectClass=group)(cn=$EscapedName))"
        $Searcher.PropertiesToLoad.Add('objectSid') | Out-Null
        $Result = $Searcher.FindOne()
        if ($Result) {
            $SidBytes = $Result.Properties['objectsid'][0]
            return ([System.Security.Principal.SecurityIdentifier]::new($SidBytes, 0)).Value
        }
    }
    catch {
        # ADSI lookup failed; fall through.
    }

    return $null
}

