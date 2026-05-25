function New-AccessRule {
    <#
    .SYNOPSIS
    Creates a FileSystemAccessRule from identity and ACL parameters.

    .DESCRIPTION
    Resolves identity to SID using NTAccount translation with ADSI fallback for
    CN/SAM mismatch scenarios, then builds a rule object.

    .NOTES
    Name       : New-AccessRule
    Author     : Darren Hollinrake
    Version    : 1.0
    DateCreated: 2026-05-19
    DateUpdated:
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Identity,

        [Parameter(Mandatory)]
        [System.Security.AccessControl.FileSystemRights]$Rights,

        [Parameter(Mandatory)]
        [System.Security.AccessControl.InheritanceFlags]$InheritanceFlags,

        [Parameter(Mandatory)]
        [System.Security.AccessControl.PropagationFlags]$PropagationFlags,

        [Parameter()]
        [System.Security.AccessControl.AccessControlType]$AccessType = [System.Security.AccessControl.AccessControlType]::Allow,

        [Parameter()]
        [switch]$AllowUnresolvedIdentity,

        [Parameter()]
        [string]$ResolutionContext = ''
    )

    # Fast path: NTAccount translation (works when Identity matches sAMAccountName).
    $Principal = $null
    try {
        $Principal = ([System.Security.Principal.NTAccount]$Identity).Translate([System.Security.Principal.SecurityIdentifier])
    }
    catch {
        # Fall through to AD Name lookup.
    }

    # Slow path: sAMAccountName differs from CN (e.g. truncated). Look up by group Name.
    if (-not $Principal) {
        try {
            $Name = if ($Identity -match '^[^\\]+\\(.+)$') { $Matches[1] } else { $Identity }
            $EscapedName = $Name -replace '\\', '\5c' -replace '\*', '\2a' -replace '\(', '\28' -replace '\)', '\29'
            $Searcher = [ADSISearcher]"(&(objectClass=group)(cn=$EscapedName))"
            $Searcher.PropertiesToLoad.Add('objectSid') | Out-Null
            $Result = $Searcher.FindOne()
            if ($Result) {
                $SidBytes = $Result.Properties['objectsid'][0]
                $Principal = [System.Security.Principal.SecurityIdentifier]::new($SidBytes, 0)
            }
        }
        catch {
            # ADSI lookup failed; principal stays null.
        }
    }

    if (-not $Principal) {
        $ContextSuffix = ''
        if (-not [string]::IsNullOrWhiteSpace($ResolutionContext)) {
            $ContextSuffix = " Context: $ResolutionContext"
        }

        if ($AllowUnresolvedIdentity) {
            Write-RunLog -Level WARN -Action 'ResolveSidFailed' -Target $Identity -Message ("Could not resolve identity '$Identity' to a SID. Skipping ACL rule.$ContextSuffix")
            return $null
        }

        throw "Cannot resolve identity '$Identity' to a SID. Ensure the account or group exists and is reachable.$ContextSuffix"
    }

    return [System.Security.AccessControl.FileSystemAccessRule]::new(
        $Principal,
        $Rights,
        $InheritanceFlags,
        $PropagationFlags,
        $AccessType
    )
}

