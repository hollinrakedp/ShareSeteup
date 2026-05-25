@{
RootModule = 'ShareSetup.psm1'
ModuleVersion = '1.0.0'
GUID = 'ab55397b-a81f-4a7d-a87e-d3c8f081aab1'
Author = 'Darren Hollinrake'
CompanyName = ''
Copyright = '(c) 2026 Darren Hollinrake. All rights reserved.'
Description = 'Configuration-driven creation of AD groups, SMB shares, and NTFS ACLs for file shares with reporting and rollback support.'

FunctionsToExport = @(
    'Invoke-ShareSetup', 'New-ShareGroup', 'Get-ShareAclReport',
    'Restore-ShareSetupAcl', 'Test-ShareConfiguration'
)

CmdletsToExport = @()
VariablesToExport = @()
AliasesToExport = @()

PrivateData = @{
    PSData = @{
        Tags = @('powershell','fileshare','acl','active-directory','smb')
    }
}
}

