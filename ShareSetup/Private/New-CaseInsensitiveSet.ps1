function New-CaseInsensitiveSet {
    <#
    .SYNOPSIS
    Creates a case-insensitive HashSet of strings.

    .NOTES
    Name       : New-CaseInsensitiveSet
    Author     : Darren Hollinrake
    Version    : 1.0
    DateCreated: 2026-05-19
    DateUpdated:
    #>
    return ,[System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
}

