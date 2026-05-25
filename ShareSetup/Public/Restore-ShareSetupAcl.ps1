function Restore-ShareSetupAcl {
    <#
    .SYNOPSIS
    Restores ACLs from a ShareSetup run folder.

    .DESCRIPTION
    Reads acl-snapshot-map.csv and re-applies saved ACL snapshots in reverse order so the most recent
    pre-change snapshot is restored first per target path.

    .NOTES
    Name       : Restore-ShareSetupAcl
    Author     : Darren Hollinrake
    Version    : 1.0
    DateCreated: 2026-05-19
    DateUpdated:

    .PARAMETER RunFolder
    Path to a run folder produced by Invoke-ShareSetup.ps1.

    .PARAMETER Tee
    Writes log entries to both log file and host output with reduced verbose noise.

    .EXAMPLE
    Previews ACL restore actions from the specified run folder.
    .\Restore-ShareSetupAcl.ps1 -RunFolder 'C:\Temp\Logs\ShareSetup\20260519-210045' -WhatIf -Verbose

    .EXAMPLE
    Restores ACLs from the specified run folder and mirrors log output to the host.
    .\Restore-ShareSetupAcl.ps1 -RunFolder 'C:\Temp\Logs\ShareSetup\20260519-210045' -Tee

    #>
    [CmdletBinding(SupportsShouldProcess = $true, ConfirmImpact = 'High')]
    param(
        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$RunFolder,

        [Parameter()]
        [switch]$Tee
    )

    Set-StrictMode -Version Latest
    $ErrorActionPreference = 'Stop'

    $Script:LogPath = $RunFolder
    $Script:LogFile = 'restore.log'
    $LogSplat = @{
        LogPath = $Script:LogPath
        LogFile = $Script:LogFile
        Tee     = [bool]$Tee
    }
    Write-LogEntry @LogSplat -StartLog

    if (-not (Test-Path -LiteralPath $RunFolder -PathType Container)) {
        throw "Run folder not found: $RunFolder"
    }

    $MapPath = Join-Path -Path $RunFolder -ChildPath 'acl-snapshot-map.csv'
    if (-not (Test-Path -LiteralPath $MapPath -PathType Leaf)) {
        throw "Snapshot map not found: $MapPath"
    }

    $Rows = Import-Csv -LiteralPath $MapPath
    if (-not $Rows -or $Rows.Count -eq 0) {
        throw "Snapshot map is empty: $MapPath"
    }

    # Restore in reverse so the latest pre-change snapshot wins for each target.
    $Grouped = $Rows | Group-Object -Property TargetPath
    foreach ($Group in $Grouped) {
        $TargetPath = $Group.Name
        if (-not (Test-Path -LiteralPath $TargetPath -PathType Container)) {
            Write-LogEntry @LogSplat -LogLevel WARN -LogMessage "Skipping missing target path: $TargetPath"
            continue
        }

        $Latest = $Group.Group | Sort-Object -Property SnapshotPath -Descending | Select-Object -First 1
        if (-not (Test-Path -LiteralPath $Latest.SnapshotPath -PathType Leaf)) {
            Write-LogEntry @LogSplat -LogLevel WARN -LogMessage "Skipping missing snapshot file: $($Latest.SnapshotPath)"
            continue
        }

        if ($PSCmdlet.ShouldProcess($TargetPath, "Restore ACL from $($Latest.SnapshotPath)")) {
            $Acl = Import-Clixml -LiteralPath $Latest.SnapshotPath
            Set-Acl -LiteralPath $TargetPath -AclObject $Acl
            Write-LogEntry @LogSplat -LogLevel INFO -LogMessage "Restored ACL on $TargetPath"
        }
    }

    Write-LogEntry @LogSplat -StopLog
}

