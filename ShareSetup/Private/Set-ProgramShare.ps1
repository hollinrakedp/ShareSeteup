function Set-ProgramShare {
    <#
    .SYNOPSIS
    Creates or validates an SMB share and applies ABE when configured.

    .NOTES
    Name       : Set-ProgramShare
    Author     : Darren Hollinrake
    Version    : 1.0
    DateCreated: 2026-05-19
    DateUpdated:
    #>
    [CmdletBinding(SupportsShouldProcess = $true)]
    param(
        [Parameter(Mandatory)]
        [string]$ShareName,

        [Parameter(Mandatory)]
        [string]$RootPath,

        [Parameter(Mandatory)]
        [hashtable]$ShareSettings
    )

    $Share = Get-SmbShare -Name $ShareName -ErrorAction SilentlyContinue

    if (-not $Share) {
        if ($PSCmdlet.ShouldProcess($ShareName, "Create SMB share for $RootPath")) {
            $Params = @{
                Name = $ShareName
                Path = $RootPath
                ErrorAction = 'Stop'
            }

            if ($ShareSettings.FullAccess.Count -gt 0) {
                $Params.FullAccess = $ShareSettings.FullAccess
            }
            if ($ShareSettings.ChangeAccess.Count -gt 0) {
                $Params.ChangeAccess = $ShareSettings.ChangeAccess
            }
            if ($ShareSettings.ReadAccess.Count -gt 0) {
                $Params.ReadAccess = $ShareSettings.ReadAccess
            }

            New-SmbShare @Params | Out-Null
            Write-RunLog -Level INFO -Action 'CreateShare' -Target $ShareName -Message "Created SMB share on $RootPath."
        }
    }
    else {
        if ($Share.Path -ne $RootPath) {
            throw "Share $ShareName exists at $($Share.Path), expected $RootPath."
        }
        Write-RunLog -Level INFO -Action 'ShareNoChange' -Target $ShareName -Message 'SMB share already exists.'
    }

    if ($ShareSettings.EnableABE) {
        $Current = Get-SmbShare -Name $ShareName -ErrorAction SilentlyContinue
        if (-not $Current) {
            $null = $PSCmdlet.ShouldProcess($ShareName, 'Enable Access-Based Enumeration')
        }
        elseif ($Current.FolderEnumerationMode -ne 'AccessBased') {
            if ($PSCmdlet.ShouldProcess($ShareName, 'Enable Access-Based Enumeration')) {
                Set-SmbShare -Name $ShareName -FolderEnumerationMode AccessBased -Confirm:$false -ErrorAction Stop
                Write-RunLog -Level INFO -Action 'EnableABE' -Target $ShareName -Message 'Enabled Access-Based Enumeration.'
            }
        }
        else {
            Write-RunLog -Level INFO -Action 'ABENoChange' -Target $ShareName -Message 'ABE already enabled.'
        }
    }
}

