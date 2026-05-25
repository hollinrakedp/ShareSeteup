$Public = @(Get-ChildItem -Path (Join-Path -Path $PSScriptRoot -ChildPath 'Public\*.ps1') -ErrorAction SilentlyContinue)
$Private = @(Get-ChildItem -Path (Join-Path -Path $PSScriptRoot -ChildPath 'Private\*.ps1') -ErrorAction SilentlyContinue)

foreach ($Script in @($Private + $Public)) {
    try {
        . $Script.FullName
    }
    catch {
        throw "Failed to import function $($Script.FullName): $($_.Exception.Message)"
    }
}

Export-ModuleMember -Function $Public.BaseName
