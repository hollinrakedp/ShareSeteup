function New-DirectoryIfMissing {
    <#
    .SYNOPSIS
    Creates a directory when it does not already exist.

    .NOTES
    Name       : New-DirectoryIfMissing
    Author     : Darren Hollinrake
    Version    : 1.0
    DateCreated: 2026-05-19
    DateUpdated:
    #>
    [CmdletBinding(SupportsShouldProcess = $true)]
    param(
        [Parameter(Mandatory)]
        [string]$Path
    )

    if (-not (Test-Path -LiteralPath $Path -PathType Container)) {
        if ($PSCmdlet.ShouldProcess($Path, 'Create directory')) {
            New-Item -Path $Path -ItemType Directory -Force | Out-Null
            Write-RunLog -Level INFO -Action 'CreateDirectory' -Target $Path -Message 'Directory created.'
        }
    }
}

