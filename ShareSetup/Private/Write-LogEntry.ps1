function Write-LogEntry {
    <#
    .SYNOPSIS
    Writes a timestamped log entry to file and stream output.

    .DESCRIPTION
    Logging helper aligned with the behavior used in your existing modules:
    supports INFO/WARN/ERROR levels, StartLog/StopLog events, optional tee,
    and optional log rotation.

    .NOTES
    Name       : Write-LogEntry
    Author     : Darren Hollinrake
    Version    : 1.0
    DateCreated: 2026-05-19
    DateUpdated:
    #>
    [CmdletBinding(SupportsShouldProcess, DefaultParameterSetName = 'LogMessage')]
    param(
        [Parameter(ParameterSetName = 'LogMessage', Position = 0, Mandatory, ValueFromPipeline, ValueFromPipelineByPropertyName)]
        [ValidateNotNullOrEmpty()]
        [Alias('LogContent', 'LogMsg')]
        [string]$LogMessage,

        [Parameter(ValueFromPipelineByPropertyName)]
        [string]$LogPath = $Script:LogPath,

        [Parameter(ValueFromPipelineByPropertyName)]
        [string]$LogFile = $Script:LogFile,

        [Parameter(ParameterSetName = 'LogMessage', ValueFromPipelineByPropertyName)]
        [ValidateSet('ERROR', 'WARN', 'INFO')]
        [Alias('Level')]
        [string]$LogLevel = 'INFO',

        [Parameter(ParameterSetName = 'StartLog')]
        [Alias('BeginLog')]
        [switch]$StartLog,

        [Parameter(ParameterSetName = 'StopLog')]
        [Alias('EndLog')]
        [switch]$StopLog,

        [Parameter(ValueFromPipelineByPropertyName)]
        [string]$TimeStampFormat = 'yyyy-MM-dd HH:mm:ss:fff',

        [Parameter(ValueFromPipelineByPropertyName)]
        [ValidateSet('Unicode', 'BigEndianUnicode', 'UTF7', 'UTF8', 'UTF32', 'ASCII', 'Default', 'OEM')]
        [string]$Encoding = 'UTF8',

        [Parameter(ValueFromPipelineByPropertyName)]
        [ValidateRange(1, [int]::MaxValue)]
        [int]$MaxFileSizeMB,

        [Parameter(ValueFromPipelineByPropertyName)]
        [ValidateRange(1, [int]::MaxValue)]
        [int]$MaxRotatedLogs = 5,

        [Parameter()]
        [switch]$Tee
    )

    begin {
        if (-not $PSBoundParameters.ContainsKey('LogPath')) {
            $CallingLogPath = $PSCmdlet.GetVariableValue('LogPath')
            if (-not [string]::IsNullOrWhiteSpace($CallingLogPath)) {
                $LogPath = $CallingLogPath
            }
        }

        if (-not $PSBoundParameters.ContainsKey('LogFile')) {
            $CallingLogFile = $PSCmdlet.GetVariableValue('LogFile')
            if (-not [string]::IsNullOrWhiteSpace($CallingLogFile)) {
                $LogFile = $CallingLogFile
            }
        }

        if ([string]::IsNullOrWhiteSpace($LogPath)) {
            $LogPath = 'C:\temp\Logs'
        }

        if ([string]::IsNullOrWhiteSpace($LogFile)) {
            $LogFile = "ShareSetup-$((Get-Date).ToString('yyyyMMdd')).log"
        }

        $LogFullPath = Join-Path -Path $LogPath -ChildPath $LogFile
        $LogDirectory = Split-Path -Path $LogFullPath -Parent

        $EncodingObject = switch ($Encoding) {
            'Unicode' { [System.Text.Encoding]::Unicode }
            'BigEndianUnicode' { [System.Text.Encoding]::BigEndianUnicode }
            'UTF7' { [System.Text.Encoding]::UTF7 }
            'UTF8' { [System.Text.UTF8Encoding]::new($false) }
            'UTF32' { [System.Text.Encoding]::UTF32 }
            'ASCII' { [System.Text.Encoding]::ASCII }
            'Default' { [System.Text.Encoding]::Default }
            'OEM' { [System.Text.Encoding]::GetEncoding([System.Console]::OutputEncoding.CodePage) }
            default { [System.Text.UTF8Encoding]::new($false) }
        }

        $CallFrame = (Get-PSCallStack)[1]
        $CallingName = if ($CallFrame.FunctionName -and $CallFrame.FunctionName -notlike '<ScriptBlock>*') {
            $CallFrame.FunctionName
        }
        elseif ($CallFrame.Command -and $CallFrame.Command -notlike '<ScriptBlock>*') {
            $CallFrame.Command
        }
        else {
            'Interactive'
        }
    }

    process {
        if (-not (Test-Path -LiteralPath $LogDirectory -PathType Container)) {
            if ($PSCmdlet.ShouldProcess($LogDirectory, 'Create log directory')) {
                New-Item -Path $LogDirectory -ItemType Directory -Force | Out-Null
            }
        }

        if (-not (Test-Path -LiteralPath $LogFullPath -PathType Leaf)) {
            if ($PSCmdlet.ShouldProcess($LogFullPath, 'Create log file')) {
                New-Item -Path $LogFullPath -ItemType File -Force | Out-Null
            }
        }

        if ($PSBoundParameters.ContainsKey('MaxFileSizeMB')) {
            $FileInfo = Get-Item -LiteralPath $LogFullPath -ErrorAction SilentlyContinue
            if ($FileInfo -and ($FileInfo.Length / 1MB) -ge $MaxFileSizeMB) {
                $rotateTimestamp = Get-Date -Format 'yyyyMMdd-HHmmss-fff'
                $BaseName = [System.IO.Path]::GetFileNameWithoutExtension($LogFullPath)
                $Ext = [System.IO.Path]::GetExtension($LogFullPath)
                $RotatedName = "${BaseName}_${rotateTimestamp}${Ext}"
                $RotatedPath = Join-Path -Path $LogDirectory -ChildPath $RotatedName

                if ($PSCmdlet.ShouldProcess($LogFullPath, "Rotate log file to $RotatedName")) {
                    Move-Item -LiteralPath $LogFullPath -Destination $RotatedPath -Force
                    New-Item -Path $LogFullPath -ItemType File -Force | Out-Null

                    $pattern = "${BaseName}_*${Ext}"
                    $rotatedFiles = Get-ChildItem -LiteralPath $LogDirectory -Filter $pattern -ErrorAction SilentlyContinue |
                        Sort-Object -Property LastWriteTime -Descending

                    if ($RotatedFiles.Count -gt $MaxRotatedLogs) {
                        $RemoveSet = $RotatedFiles | Select-Object -Skip $MaxRotatedLogs
                        foreach ($OldFile in $RemoveSet) {
                            Remove-Item -LiteralPath $OldFile.FullName -Force
                        }
                    }
                }
            }
        }

        switch ($PSCmdlet.ParameterSetName) {
            'StartLog' {
                $StartMessage = "***** Start `"$CallingName`" *****"
                Write-LogEntry -LogMessage $StartMessage -LogPath $LogPath -LogFile $LogFile -LogLevel INFO -Encoding $Encoding -Tee:$Tee
                return
            }
            'StopLog' {
                $StopMessage = "***** Stop `"$CallingName`" *****"
                Write-LogEntry -LogMessage $StopMessage -LogPath $LogPath -LogFile $LogFile -LogLevel INFO -Encoding $Encoding -Tee:$Tee
                return
            }
            default {
                $Timestamp = Get-Date -Format $TimeStampFormat
                $Entry = "{0} {1}: {2}" -f $Timestamp, $LogLevel.ToUpperInvariant(), $LogMessage

                if (-not (Test-Path -LiteralPath $LogFullPath -PathType Leaf)) {
                    # Log file does not exist (e.g. skipped by -WhatIf); emit to stream only.
                    switch ($LogLevel) {
                        'ERROR' { Write-Verbose ("ERROR: {0}" -f $LogMessage) }
                        'WARN'  { Write-Warning $LogMessage }
                        'INFO'  { Write-Verbose $LogMessage }
                    }
                    return
                }

                $stream = [System.IO.File]::Open($LogFullPath, [System.IO.FileMode]::Append, [System.IO.FileAccess]::Write, [System.IO.FileShare]::ReadWrite)
                try {
                    $writer = [System.IO.StreamWriter]::new($stream, $encodingObject)
                    try {
                        $writer.WriteLine($Entry)
                    }
                    finally {
                        $writer.Dispose()
                    }
                }
                finally {
                    $stream.Dispose()
                }

                if ($Tee) {
                    Write-Host $Entry
                }

                switch ($LogLevel) {
                    'ERROR' { Write-Verbose ("ERROR: {0}" -f $LogMessage) }
                    'WARN' { Write-Warning $LogMessage }
                    'INFO' { Write-Verbose $LogMessage }
                }
            }
        }
    }
}
