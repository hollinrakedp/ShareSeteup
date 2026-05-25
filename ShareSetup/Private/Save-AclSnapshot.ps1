function Save-AclSnapshot {
    <#
    .SYNOPSIS
    Saves a one-time ACL snapshot for a target path in the current run folder.

    .NOTES
    Name       : Save-AclSnapshot
    Author     : Darren Hollinrake
    Version    : 1.0
    DateCreated: 2026-05-19
    DateUpdated:
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Path,

        [Parameter(Mandatory)]
        [string]$SnapshotName
    )

    if (-not $script:KeepAclSnapshotXml) {
        return
    }

    if (-not (Test-Path -LiteralPath $Path -PathType Container)) {
        return
    }

    $SafeName = $SnapshotName -replace '[^a-zA-Z0-9_-]', '_'
    $SnapshotPath = Join-Path -Path $script:RunFolder -ChildPath ("ACL-{0}.clixml" -f $SafeName)

    if (-not (Test-Path -LiteralPath $SnapshotPath)) {
        Get-Acl -LiteralPath $Path | Export-Clixml -LiteralPath $SnapshotPath
        Write-RunLog -Level INFO -Action 'SnapshotAcl' -Target $Path -Message "Saved ACL snapshot to $SnapshotPath"

        [pscustomobject]@{
            SnapshotName = $SafeName
            SnapshotPath = $SnapshotPath
            TargetPath = $Path
        } | Export-Csv -LiteralPath $script:SnapshotMapPath -NoTypeInformation -Append
    }
}

