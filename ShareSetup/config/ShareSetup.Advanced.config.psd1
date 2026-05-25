@{
    Settings = @{
        # Valid Values: 'Basic'|'Advanced'
        # Advanced mode adds Subfolders[].Access policy handling.
        ConfigurationType = 'Advanced'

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
                # {1} => Contractor company or subfolder name (template dependent)
                Read                 = 'ACL_{0}_Read'
                Modify               = 'ACL_{0}_Modify'
                Users                = '{0} Users'
                Owner                = '{0} Owner'
                ContractorsRole      = '{0} Contractors'
                ContractorCompanyRole = '{0} Contractors - {1}'
                SubfolderRead        = 'ACL_{0}_{1}_Read'
                SubfolderModify      = 'ACL_{0}_{1}_Modify'
                SubfolderTraverse    = 'ACL_{0}_{1}_Traverse'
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

    # Program entries for Advanced mode.
    # ContractorCompanies declares allowed values for Role:ContractorCompany:<Company> references.
    # Subfolders[].Name must be single-level (no path separators).
    Programs = @(
        @{
            Name = 'Sunrise'
            Path = 'Sunrise'
            Enabled = $true

            ContractorCompanies = @(
                @{ Company = 'Company01' },
                @{ Company = 'Company02' }
            )

            # Access reference syntax supported in Read/Modify/Traverse:
            # - Role:Users
            # - Role:Owner
            # - Role:Contractors
            # - Role:ContractorCompany:<CompanyName>
            # - Explicit principal, e.g. MYDOMAIN\Program Managers
            Subfolders = @(
                @{
                    Name = 'Common'
                    Enabled = $true
                    # Sensitive=$true breaks inheritance on the subfolder.
                    Sensitive = $false
                    Access = @{
                        Read = @('Role:Users')
                        Modify = @('Role:Users')
                        Traverse = @('Role:Users')
                    }
                },
                @{
                    Name = 'Deliverables'
                    Enabled = $true
                    Sensitive = $false
                    Access = @{
                        Read = @('Role:Users', 'Role:Contractors')
                        Modify = @('Role:Users')
                        Traverse = @('Role:Users', 'Role:Contractors')
                    }
                },
                @{
                    Name = 'Finance'
                    Enabled = $true
                    Sensitive = $true
                    Access = @{
                        Read = @('MYDOMAIN\Program Managers')
                        Modify = @('MYDOMAIN\Finance Team')
                        Traverse = @('MYDOMAIN\Program Managers', 'MYDOMAIN\Finance Team')
                    }
                },
                @{
                    Name = 'Software Developers'
                    Enabled = $true
                    Sensitive = $false
                    Access = @{
                        Read = @('Role:Users')
                        Modify = @('Role:ContractorCompany:Company02')
                        Traverse = @('Role:Users', 'Role:ContractorCompany:Company02')
                    }
                },
                @{
                    Name = 'Hardware Developers'
                    Enabled = $true
                    Sensitive = $false
                    Access = @{
                        Read = @('Role:Users')
                        Modify = @('Role:ContractorCompany:Company01')
                        Traverse = @('Role:Users', 'Role:ContractorCompany:Company01')
                    }
                },
                @{
                    Name = 'QA'
                    Enabled = $true
                    Sensitive = $false
                    Access = @{
                        Read = @('Role:Users')
                        Modify = @('Role:Users')
                        Traverse = @('Role:Users')
                    }
                }
            )
        }
    )
}

