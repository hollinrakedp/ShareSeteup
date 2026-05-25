function Write-RunLog {
    <#
    .SYNOPSIS
    Writes standardized operation log entries for ShareSetup runs.

    .DESCRIPTION
    Wraps Write-LogEntry and operation CSV tracking, with WhatIf-aware stream-only
    behavior and optional Tee output.

    .NOTES
    Name       : Write-RunLog
    Author     : Darren Hollinrake
    Version    : 1.0
    DateCreated: 2026-05-19
    DateUpdated:
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [ValidateSet('INFO', 'WARN', 'ERROR')]
        [string]$Level,

        [Parameter(Mandatory)]
        [string]$Message,

        [Parameter()]
        [string]$Target = '',

        [Parameter()]
        [string]$Action = '',

        [Parameter()]
        [switch]$Tee
    )

    if ([string]::IsNullOrWhiteSpace($script:LogPath)) {
        $script:LogPath = 'C:\Temp\Logs\ShareSetup'
    }
    if ([string]::IsNullOrWhiteSpace($script:LogFile)) {
        $script:LogFile = "ShareSetup-$((Get-Date).ToString('yyyyMMdd')).log"
    }

    $StreamMessage = if ([string]::IsNullOrWhiteSpace($Action)) {
        $Message
    }
    elseif ([string]::IsNullOrWhiteSpace($Target)) {
        "[$Action] $Message"
    }
    else {
        "[$Action][$Target] $Message"
    }

    $UseTee = $false
    if ($PSBoundParameters.ContainsKey('Tee')) {
        $UseTee = [bool]$Tee
    }
    elseif (Get-Variable -Scope Script -Name UseLogTee -ErrorAction SilentlyContinue) {
        $UseTee = [bool]$script:UseLogTee
    }

    # In WhatIf mode, avoid filesystem side effects and emit stream-only logging.
    if ($WhatIfPreference) {
        if ($UseTee) {
            Write-Host $StreamMessage
            return
        }

        switch ($Level) {
            'ERROR' { Write-Verbose ("ERROR: {0}" -f $StreamMessage) }
            'WARN'  { Write-Warning $StreamMessage }
            'INFO'  { Write-Verbose $StreamMessage }
        }
        return
    }

    $LogEntryParams = @{
        LogPath    = $script:LogPath
        LogFile    = $script:LogFile
        LogMessage = $Message
        LogLevel   = $Level
        Tee        = $UseTee
    }
    Write-LogEntry @LogEntryParams

    $Timestamp = Get-Date

    $KeepCsv = $false
    if (Get-Variable -Scope Script -Name KeepOperationLogCsv -ErrorAction SilentlyContinue) {
        $KeepCsv = [bool]$script:KeepOperationLogCsv
    }

    if ($KeepCsv -and -not [string]::IsNullOrWhiteSpace($script:OpCsvPath)) {
        $Obj = [pscustomobject]@{
            Timestamp = $Timestamp
            Level = $Level
            Action = $Action
            Target = $Target
            Message = $Message
        }
        $Obj | Export-Csv -LiteralPath $script:OpCsvPath -NoTypeInformation -Append
    }
}


