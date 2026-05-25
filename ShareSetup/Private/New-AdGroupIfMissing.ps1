function New-AdGroupIfMissing {
    <#
    .SYNOPSIS
    Creates an AD group if it does not exist and returns the group object.

    .DESCRIPTION
    Applies deterministic sAMAccountName compaction, optional description update,
    and idempotent create/update behavior with ShouldProcess support.

    .NOTES
    Name       : New-AdGroupIfMissing
    Author     : Darren Hollinrake
    Version    : 1.0
    DateCreated: 2026-05-19
    DateUpdated:
    #>
    [CmdletBinding(SupportsShouldProcess = $true)]
    param(
        [Parameter(Mandatory)]
        [string]$GroupName,

        [Parameter(Mandatory)]
        [string]$Scope,

        [Parameter(Mandatory)]
        [string]$Category,

        [Parameter()]
        [string]$SearchBase,

        [Parameter()]
        [string]$Description,

        [Parameter()]
        [string]$SamPrefix = ''
    )

    $group = Get-ADGroup -Filter "Name -eq '$($GroupName.Replace("'","''"))'" -Properties Description -ErrorAction SilentlyContinue

    if (-not $group) {
        $SamBodyMax = 20 - $SamPrefix.Length
        if ($SamBodyMax -lt 1) {
            throw "SamPrefix '$SamPrefix' is too long to fit within sAMAccountName length limits."
        }

        $Sha1 = [System.Security.Cryptography.SHA1]::Create()
        try {
            $hashBytes = $Sha1.ComputeHash([System.Text.Encoding]::UTF8.GetBytes($GroupName))
            $hashHex = ([System.BitConverter]::ToString($hashBytes)).Replace('-', '')
        }
        finally {
            $Sha1.Dispose()
        }

        # Normalize for sAMAccountName readability.
        $NormalizedName = ($GroupName -replace '\s+', '_') -replace '[^A-Za-z0-9_\-~]', ''

        # DOS-style compaction for names like ACL_<Program>_<Permission> and <Program>_<Role>:
        # keep structural prefix/suffix, shrink only the middle part to fit.
        $patternMatch = [regex]::Match($NormalizedName, '^(?<prefix>(?:ACL_)?)(?<middle>.+?)(?<suffix>_(?:Read|Modify|Users|Owner))$')
        $PrefixPart = ''
        $MiddlePart = ''
        $SuffixPart = ''
        $MiddleMax = -1
        if ($patternMatch.Success) {
            $PrefixPart = $patternMatch.Groups['prefix'].Value
            $MiddlePart = $patternMatch.Groups['middle'].Value
            $SuffixPart = $patternMatch.Groups['suffix'].Value
            $MiddleMax = $SamBodyMax - $PrefixPart.Length - $SuffixPart.Length
        }

        if ($GroupName.Length -le $SamBodyMax) {
            $SamBody = if ($NormalizedName.Length -gt $SamBodyMax) {
                $NormalizedName.Substring(0, $SamBodyMax)
            }
            else {
                $NormalizedName
            }
        }
        else {
            $SamBody = $null
            if ($patternMatch.Success) {
                if ($MiddleMax -ge 1) {
                    $MiddleValue = if ($MiddlePart.Length -gt $MiddleMax) {
                        $MiddlePart.Substring(0, $MiddleMax)
                    }
                    else {
                        $MiddlePart
                    }

                    $SamBody = $PrefixPart + $MiddleValue + $SuffixPart
                }
            }

            if ([string]::IsNullOrEmpty($SamBody)) {
                # Fallback for non-pattern names: simple readable truncation.
                $SamBody = $NormalizedName.Substring(0, [Math]::Min($SamBodyMax, $NormalizedName.Length))
            }
        }

        $Sam = "{0}{1}" -f $SamPrefix, $SamBody

        # If compacted SAM collides with an existing different group, retry with DOS-like ~X marker.
        $SamLookup = $Sam.Replace("'", "''")
        $ExistingSam = Get-ADGroup -Filter "SamAccountName -eq '$SamLookup'" -ErrorAction SilentlyContinue
        if ($ExistingSam -and $ExistingSam.Name -ne $GroupName) {
            for ($i = 0; $i -lt 6; $i++) {
                if ($patternMatch.Success -and $MiddleMax -ge 3) {
                    $StemLen = $MiddleMax - 2
                    $MiddleValue = if ($MiddlePart.Length -gt $StemLen) {
                        $MiddlePart.Substring(0, $StemLen)
                    }
                    else {
                        $MiddlePart
                    }
                    $candidateBody = $PrefixPart + $MiddleValue + '~' + $hashHex.Substring($i, 1) + $SuffixPart
                }
                else {
                    $fallbackStemLen = [Math]::Max(1, $SamBodyMax - 2)
                    $fallbackStem = $NormalizedName.Substring(0, [Math]::Min($fallbackStemLen, $NormalizedName.Length))
                    $candidateBody = $fallbackStem + '~' + $hashHex.Substring($i, 1)
                }

                if ($candidateBody.Length -gt $SamBodyMax) {
                    $candidateBody = $candidateBody.Substring(0, $SamBodyMax)
                }

                $candidateSam = "{0}{1}" -f $SamPrefix, $candidateBody
                $candidateLookup = $candidateSam.Replace("'", "''")
                $candidateExisting = Get-ADGroup -Filter "SamAccountName -eq '$candidateLookup'" -ErrorAction SilentlyContinue
                if (-not $candidateExisting -or $candidateExisting.Name -eq $GroupName) {
                    $SamBody = $candidateBody
                    $Sam = $candidateSam
                    break
                }
            }
        }

        $NewParams = @{
            Name = $GroupName
            SamAccountName = $Sam
            GroupScope = $Scope
            GroupCategory = $Category
            Path = $null
            ErrorAction = 'Stop'
        }

        if (-not [string]::IsNullOrWhiteSpace($SearchBase)) {
            $NewParams.Path = $SearchBase
        }
        else {
            $null = $NewParams.Remove('Path')
        }

        if (-not [string]::IsNullOrWhiteSpace($Description)) {
            $NewParams.Description = $Description
        }

        if ($PSCmdlet.ShouldProcess($GroupName, 'Create AD group')) {
            New-ADGroup @NewParams | Out-Null
            Write-RunLog -Level INFO -Action 'CreateGroup' -Target $GroupName -Message "Created AD group '$GroupName' (sAMAccountName: $Sam)."
            $Group = Get-ADGroup -Filter "Name -eq '$($GroupName.Replace("'","''"))'" -Properties Description -ErrorAction Stop
        }
    }
    else {
        Write-RunLog -Level INFO -Action 'GroupNoChange' -Target $GroupName -Message "AD group '$GroupName' already exists."
    }

    if ($Group -and -not [string]::IsNullOrWhiteSpace($Description) -and ([string]$Group.Description -ne [string]$Description)) {
        if ($PSCmdlet.ShouldProcess($GroupName, 'Set AD group description')) {
            Set-ADGroup -Identity $Group.DistinguishedName -Description $Description -ErrorAction Stop
            Write-RunLog -Level INFO -Action 'SetGroupDescription' -Target $GroupName -Message 'Updated AD group description.'
            $Group = Get-ADGroup -Identity $Group.DistinguishedName -Properties Description -ErrorAction Stop
        }
    }

    return $Group
}

