@{
    Settings = @{
        # Valid Values: 'Basic'|'Advanced'
        # Basic mode manages root + program folder ACL model only.
        ConfigurationType = 'Basic'

        # Root folder where program subdirectories are created.
        RootPath = 'D:\Shares\Program'

        # SMB share name.
        ShareName = 'Program'

        # NetBIOS domain prefix used for DOMAIN\Group identities.
        DomainNetBIOSName = 'MYDOMAIN'

        # Admin group granted FullControl on root/program folders.
        AdminFullGroupName = 'ACL_FSAdmin_Full'

        GroupSettings = @{
            # When $true, New-ShareGroup creates/validates groups.
            CreateGroups = $true
            # Valid Values: 'Global'|'DomainLocal'|'Universal'
            GroupScope = 'Global'
            # Valid Values: 'Security'|'Distribution'
            GroupCategory = 'Security'
            # Optional OU DN target for new groups.
            SearchBase = ''
            NameTemplate = @{
                # {0} => Programs[].Name
                Read   = 'ACL_{0}_Read'
                Modify = 'ACL_{0}_Modify'
                Users  = '{0} Users'
                Owner  = '{0} Owner'
            }
            DescriptionTemplate = @{
                # {0} => Programs[].Name
                Read      = 'Program Share: {0} - Read group'
                Modify    = 'Program Share: {0} - Modify group'
                Users     = 'Program: {0} - Users group'
                Owner     = 'Program: {0} - Owner group'
                AdminFull = 'File Share Administrators'
            }
        }

        ShareSettings = @{
            # Create/update SMB share at Settings.RootPath.
            CreateOrUpdateShare = $true
            # Access Based Enumeration toggle.
            EnableABE = $true
            # SMB share permissions.
            FullAccess = @('Administrators')
            ChangeAccess = @('Domain Users')
            ReadAccess = @()
        }

        PermissionSettings = @{
            # AddOnly: add missing ACLs only.
            # Enforce: remove unmanaged explicit Allow rules.
            Mode = 'AddOnly'
            # Always preserved during enforce cleanup.
            PreserveBuiltInPrincipals = @(
                'NT AUTHORITY\SYSTEM',
                'BUILTIN\Administrators',
                'CREATOR OWNER'
            )
        }

        Logging = @{
            # Run logs and snapshots are written under timestamped subfolders.
            LogRoot = 'C:\Temp\Logs\ShareSetup'
            KeepAclSnapshotXml = $true
            KeepOperationLogCsv = $true
        }
    }

    # Program entries for Basic mode.
    # Each entry must provide Name. Path defaults to Name when omitted.
    Programs = @(
        @{
            Name = 'Sunrise'
            Path = 'Sunrise'
            Enabled = $true
        }
    )
}

