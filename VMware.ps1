function Disconnect-vCenters {
    <#
    .SYNOPSIS
        Disconnects from all connected vCenter servers

    .DESCRIPTION
        Disconnects from all currently connected vCenter servers using Disconnect-VIServer.
        Reports the number of vCenters disconnected.

    .PARAMETER vCenters
        Optional list of specific vCenters to disconnect from

    .EXAMPLE
        Disconnect-vCenters

        Disconnects from all connected vCenters

    .NOTES
        NAME:       Disconnect-vCenters
        AUTHOR:     Marc Mitsialis
        EMAIL:      marc.mitsialis@gmail.com
        LASTEDIT:   2024-12-06
        VERSION:    1.0.0
        CHANGELOG:
            1.0.0 - Initial release with standardised coding practise.
    #>
    [CmdletBinding()]
    param (
        # List of vCenters to disconnect
        [Parameter(ValueFromPipeline = $true, ValueFromPipelineByPropertyName = $true)]
        [string[]]$vCenters
    )

    begin {
        $vcConnected = $global:DefaultVIServers.Count

    }

    process {
        Disconnect-VIServer -Confirm:$false -Server *
    }

    end {
        Write-Host "$($vcConnected - $global:DefaultVIServers.Count) of $vcConnected vCenters disconnected!"
    }
}

function Connect-vCenters {
    <#
    .SYNOPSIS
        Connects to multiple vCenter servers

    .DESCRIPTION
        Establishes connections to a list of vCenter servers using provided credentials.
        Can run in quiet mode or display progress information.

    .PARAMETER vCenterList
        Array of vCenter server names to connect to

    .PARAMETER MyAdminCredential
        PSCredential object for vCenter authentication

    .PARAMETER runQuiet
        Switch to suppress progress output

    .EXAMPLE
        Connect-vCenters -vCenterList @("vcenter1.domain.com","vcenter2.domain.com") -MyAdminCredential $cred

        Connects to multiple vCenters with specified credentials

    .NOTES
        NAME:       Connect-vCenters
        AUTHOR:     Marc Mitsialis
        EMAIL:      marc.mitsialis@gmail.com
        LASTEDIT:   2024-12-06
        VERSION:    1.0.0
        CHANGELOG:
            1.0.0 - Initial release with standardised coding practise.
    #>
    [CmdletBinding()]
    param (
        # Collection of vCenters
        [Parameter(ValueFromPipeline = $true, ValueFromPipelineByPropertyName = $true)]
        [string[]]
        $vCenterList,
        # Credential for vCenter access
        [Parameter(ValueFromPipeline = $true, ValueFromPipelineByPropertyName = $true)]
        [pscredential]
        $MyAdminCredential,
        # Run quietely, or Show the connected vCenters and progress
        [Parameter(Mandatory = $false, ValueFromPipeline = $true, ValueFromPipelineByPropertyName = $true)]
        [switch]
        $runQuiet = $false
    )

    begin {
        $VerbosePreference = 'SilentlyContinue'
        $DebugPreference = 'SilentlyContinue'
        $WarningPreference = 'SilentlyContinue'

        if ( ! $MyAdminCredential -and $global:MyAdminCredential) {
            $MyAdminCredential = $global:MyAdminCredential
        } elseif ( ! $MyAdminCredential -and ! $global:MyAdminCredential) {
            $MyAdminCredential = Get-Credential
        }

        if ( ! $vCenterList -and ! $global:vCenterList ) {
            Write-Error -Message 'No vCenterlist' -ErrorId 2
        } elseif ( ! $vCenterList -and $global:vCenterList ) {
            $vCenterList = $global:vCenterList
        }
        $vcConnections = @()
    }

    process {
        foreach ( $vCenter in $vCenterList) {
            switch ($runQuiet) {
                $true {  }
                Default {
                    $progressParameters = @{
                        activity        = "Connect to: $vCenter"
                        percentComplete = $( $($vCenterList.IndexOf($vCenter) + 1 ) / $($vCenterList.Count) * 100 )
                    }
                    Write-Progress @progressParameters
                }
            }

            $vcConnection = Connect-VIServer -Server $vCenter -Credential $MyAdminCredential
            $vcConnections += $vcConnection
        }
    }

    end {
        $VerbosePreference = 'SilentlyContinue'
        $WarningPreference = 'Continue'
        $DebugPreference = 'SilentlyContinue'
        $vcNotConnected = $vCenterList | Where-Object { $_ -inotin $global:DefaultVIServers.Name }
        $vcNotConnected = $vcNotConnected | Sort-Object
        $vcNotConnectedList = ''
        foreach ($ncvc in $vcNotConnected) {
            $vcNotConnectedList += "$ncvc.Name; `n"
        }
        $vcConnected = $global:DefaultVIServers | Sort-Object -Property Name | Select-Object -Property Name, Version, User
        switch ($runQuiet) {
            $true {
                if ($($vcNotConnected.Count ) -gt 0 ) {
                    Write-Warning -Message "$($global:DefaultVIServers.Count) of $($vCenterList.Count) connected"
                    Write-Warning "Not connected vCenters are: `n$vcNotConnectedList"
                }
            }
            Default {
                Write-Host "$($global:DefaultVIServers.Count) of $($vCenterList.Count) connected"
                Write-Host "$($vcConnections.Count) VC's connected"
                Write-Information "$($global:DefaultVIServers.Count) of $($vCenterList.Count) connected"
                Write-Host 'Connected vCenters are: '
                $vcConnected
                Write-Information 'Connected vCenters are: ' $vcConnected
                if ( $vcNotConnected -gt 0 ) {
                    Write-Warning "Not connected vCenters are: `n$vcNotConnectedList"
                }
            }
        }
    }

}

function Get-vmDetails {
    <#
    .SYNOPSIS
        Retrieves detailed information about VMware virtual machines

    .DESCRIPTION
        Collects comprehensive VM configuration details including hardware, network,
        storage, and guest OS information from specified virtual machines.

    .PARAMETER vms
        Array of VM objects to retrieve details from

    .PARAMETER runQuiet
        Switch to suppress progress output

    .EXAMPLE
        Get-VM | Get-vmDetails

        Retrieves detailed information for all VMs

    .NOTES
        NAME:       Get-vmDetails
        AUTHOR:     Marc Mitsialis
        EMAIL:      marc.mitsialis@gmail.com
        LASTEDIT:   2024-12-06
        VERSION:    1.0.0
        CHANGELOG:
            1.0.0 - Initial release with standardised coding practise.
    #>
    [CmdletBinding()]
    param (
        # Input list of VMs
        [Parameter(Mandatory = $true, ValueFromPipeline = $true, ValueFromPipelineByPropertyName = $true )]
        [Object[]]$vms,
        # Run quietely
        [Parameter(Mandatory = $false, ValueFromPipeline = $true, ValueFromPipelineByPropertyName = $true)]
        [switch]
        $runQuiet = $false
    )

    begin {
        $vmDetails = @()
    }

    process {



        foreach ($vm in $vms) {
            switch ($runQuiet) {
                $true {  }
                Default {
                    $progressParameters = @{
                        activity        = "Getting VM Details for : $vm"
                        percentComplete = $( $($vms.IndexOf($vm) + 1 ) / $($vms.Count) * 100 )
                    }
                    Write-Progress @progressParameters
                }
            }



            $result = $vm | Select-Object -Property Name,
            @{ N = 'vCenter' ; E = { $($_.vmhost.parent.ExtensionData.Client.ServiceUrl) -replace '/sdk', '' } },
            @{ N = 'VMwareCluster'  ; E = { $_.VMhost.Parent.Name } },
                        @{ N = 'Folder'; E = {
                    if ( $_.Folder.Parent.Type -eq 'VM' ) {
                        "$($_.Folder.Parent.Name)\$($_.Folder.Name)"
                    } else { ".\$($_.Folder.Name)" }
                }
            },
            PowerState,
            @{ N = 'HostName' ; E = { $_.Guest.ExtensionData.HostName } },
            @{ N = 'GuestPrimaryIP' ; E = { $_.ExtensionData.Guest.IPAddress } },
            @{ N = 'GuestOSFullName' ; E = { $_.ExtensionData.Guest.OSFullName } },
            @{ N = 'LogicalCPU' ; E = { ( ($_.NumCpu) * ($_.CoresPerSocket) )  } },
            NumCpu,
            CoresPerSocket,
            @{ N = 'RAMGiB'  ; E = { $_.MemoryGB } },
            @{ N = 'ProvisionedSpaceGiB' ; E = { [math]::Round( $_.ProvisionedSpaceGB, 0 ) } },
            @{ N = 'UsedSpaceGiB' ; E = { [math]::Round( $_.UsedSpaceGB , 0 ) } },
            @{ N = 'Type'; E= { if ( $_.ExtensionData.Config.ManagedBy -ne $null ) { 
                $_.ExtensionData.Config.ManagedBy.ExtensionKey 
                } 
                else { "VirtualMachine" }
                }
            },
            @{ N = 'GuestToolsStatus' ; E = { $_.ExtensionData.Guest.ToolsStatus } },
            @{ N = 'GuestToolsVersion' ; E = { $_.ExtensionData.Guest.ToolsVersion } },
            @{ N = 'GuestToolsInstallType' ; E = { $_.ExtensionData.Guest.ToolsInstallType } },
            @{ N = 'GuestiD' ; E = { $_.ExtensionData.Guest.GuestiD } },
            @{ N = 'GuestHwVersion' ; E = { $_.ExtensionData.Guest.HwVersion } }
            $vmDetails += $result
        }
    }

    end {
        $vmDetails = $vmDetails | Sort-Object -Property Name
        return $vmDetails
    }
}

function Get-vmwSCSIControllers {
    <#
    .SYNOPSIS
        Retrieves SCSI controller information from VMware virtual machines

    .DESCRIPTION
        Collects detailed SCSI controller configuration from one or more VMware VMs,
        including controller type, bus number, and attached devices.

    .PARAMETER vms
        Array of VM objects to query for SCSI controller information

    .PARAMETER runQuiet
        Suppresses progress output when specified

    .EXAMPLE
        Get-VM "Server01" | Get-vmwSCSIControllers

        Retrieves SCSI controller information for Server01

    .EXAMPLE
        Get-VM | Get-vmwSCSIControllers -runQuiet

        Retrieves SCSI controller information for all VMs without progress output

    .NOTES
        NAME:       Get-vmwSCSIControllers
        AUTHOR:     Marc Mitsialis
        EMAIL:      marc.mitsialis@gmail.com
        LASTEDIT:   2024-12-06
        VERSION:    1.0.0
        CHANGELOG:
            1.0.0 - Initial release with standardised coding practise.
    #>
    [CmdletBinding()]
    param (
        # Input list of VMs
        [Parameter(Mandatory = $true, ValueFromPipeline = $true, ValueFromPipelineByPropertyName = $true )]
        [Object[]]$vms,
        # Run quietely
        [Parameter(Mandatory = $false, ValueFromPipeline = $true, ValueFromPipelineByPropertyName = $true)]
        [switch]
        $runQuiet = $false
    )

    begin {
        $vmwScsiControllers = @()
    }

    process {
        foreach ( $vm in $vms) {

            switch ($runQuiet) {
                $true {  }
                Default {
                    $progressParameters = @{
                        activity        = "Get SCSI Controllers for: $vm"
                        percentComplete = $( $($vms.IndexOf($vm) + 1 ) / $($vms.Count) * 100 )
                    }
                    Write-Progress @progressParameters
                }
            }

            $result = Get-ScsiController -VM $vm | Select-Object -Property @{ N = 'VM'; e = { $_.Parent } },
            Name,
            Type,
            BusSharingMode,
            UnitNumber,
            Key
        }
        $vmwScsiControllers += $result
    }

    end {
        $vmwScsiControllers += $vmwScsiControllers | Sort-Object -Property VM, Key, Name, UnitNumber

        Return $vmwScsiControllers
    }

}

function Get-vmDisksInfo {
    <#
    .SYNOPSIS
        Retrieves disk information from VMware virtual machines

    .DESCRIPTION
        Collects comprehensive disk configuration details from one or more VMware VMs,
        including disk type, capacity, provisioning, and multiwriter settings.

    .PARAMETER vms
        Array of VM objects to query for disk information

    .PARAMETER runQuiet
        Suppresses progress output when specified

    .EXAMPLE
        Get-VM "Server01" | Get-vmDisksInfo

        Retrieves disk information for Server01

    .EXAMPLE
        Get-VM | Get-vmDisksInfo -runQuiet

        Retrieves disk information for all VMs without progress output

    .NOTES
        NAME:       Get-vmDisksInfo
        AUTHOR:     Marc Mitsialis
        EMAIL:      marc.mitsialis@gmail.com
        LASTEDIT:   2024-12-06
        VERSION:    1.0.0
        CHANGELOG:
            1.0.0 - Initial release with standardised coding practise.
    #>

    # NOTE # [PowerCLI Script to list VMs not specifically set to Thick Eager Zeroed](https://www.thelowercasew.com/powercli-script-to-list-vms-not-specifically-set-to-thick-eager-zeroed)
    # NOTE # [Useful PowerCLI cmdlets for managing hard disks | TechTarget](https://www.techtarget.com/searchvmware/tip/Useful-PowerCLI-cmdlets-for-managing-hard-disks)
    # NOTE # [Solved: Re: need to check multiwriter is enabled in VM - Page 2 - VMware Technology Network VMTN](https://communities.vmware.com/t5/VMware-PowerCLI-Discussions/need-to-check-multiwriter-is-enabled-in-VM/m-p/948381)

    [CmdletBinding()]
    param (
        # Input list of VMs
        [Parameter(Mandatory = $true, ValueFromPipeline = $true, ValueFromPipelineByPropertyName = $true )]
        [Object[]]$vms,
        # Run quietely
        [Parameter(Mandatory = $false, ValueFromPipeline = $true, ValueFromPipelineByPropertyName = $true)]
        [switch]
        $runQuiet = $false
    )

    begin {
        $vmDisksInfo = @()
    }

    process {
        foreach ( $vm in $vms) {
            switch ($runQuiet) {
                $true {  }
                Default {
                    $progressParameters = @{
                        activity        = "Get VM Disks for : $vm"
                        percentComplete = $( $($vms.IndexOf($vm) + 1 ) / $($vms.Count) * 100 )
                    }
                    Write-Progress @progressParameters
                }
            }

            $vmDisks = Get-HardDisk -VM $vm
            $result = $vmDisks | Select-Object -Property @{ N = 'VM'; E = { ( Get-VM -Id $_.ParentID ).Name } },
            @{ N = 'Folder'; E = {
                    if ( $_.Parent.Folder.Parent.Type -eq 'VM' ) {
                        "$($_.Parent.Folder.Parent.Name)\$($_.Folder.Name)"
                    } else {
                        ".\$($_.Parent.Folder.Name)"
                    }
                }
            },
            @{ N = 'VMwareCluster'  ; E = { $_.Parent.VMhost.Parent.Name } },
            Name,
            @{ N = 'SCSI ID'; E = { 'SCSI' + $_.ExtensionData.ControllerKey + ':' + $_.ExtensionData.UnitNumber } },
            @{ N = 'CapacityGiB'; E = { $_.CapacityGB } },
            DiskType,
            StorageFormat,
            @{ N = 'MultiWriter'; E = { $_.ExtensionData.Backing.Sharing } },
            Persistence,
            Filename,
            @{ N = 'Key'; E = { $_.ExtensionData.Key } } | Sort-Object -Property VM, Key
            $vmDisksInfo += $result
        }

    }

    end {

        Return $vmDisksInfo
    }
}

function Get-vmDisksDetailed {
    <#
    .SYNOPSIS
        Retrieves detailed disk information from VMware virtual machines with distinct rows per LUN extent

    .DESCRIPTION
        Collects comprehensive and detailed disk configuration from one or more VMware VMs,
        including extended disk properties, SCSI addressing, and low-level configuration details.

        IMPORTANT: This function creates one output row per LUN extent. For datastores spanning
        multiple LUNs (multi-extent datastores), the same VM disk will appear on multiple rows,
        each with a different LUNWWID. This design is optimized for storage migration planning
        where tracking individual LUN usage is critical.

        Output includes:
        - VM and disk identification (VM name, VMDK name, SCSI ID)
        - Disk configuration (capacity, type, format, multiwriter status)
        - Datastore details (name, capacity, free space, allocation percentage)
        - LUN identification (LUNWWID for each extent)

        Performance: Caches datastore lookups to minimize vCenter API calls (1 call per disk
        instead of 6+), significantly improving execution time for large environments.

    .PARAMETER vms
        Array of VM objects to query for detailed disk information.
        Accepts pipeline input from Get-VM.

    .PARAMETER runQuiet
        Suppresses progress output when specified.
        Use this switch when running in automated scripts or processing large VM collections.

    .EXAMPLE
        Get-VM "Server01" | Get-vmDisksDetailed

        Retrieves detailed disk information for Server01, including all LUN extents.

    .EXAMPLE
        Get-VM | Get-vmDisksDetailed -runQuiet

        Retrieves detailed disk information for all VMs without progress output.
        Useful for large-scale data collection.

    .EXAMPLE
        # LUN Migration Planning: Find all VMs using a specific LUN
        $diskDetails = Get-VM | Get-vmDisksDetailed
        $diskDetails | Where-Object { $_.LUNWWID -eq "naa.600507680282018bc8000000000000ab" } |
            Select-Object VM, VMDKName, CapacityGiB, DataStore |
            Format-Table -AutoSize

        Identifies all VMs and their disks residing on a specific LUN by WWID.
        Critical for planning LUN decommissions or storage migrations.

    .EXAMPLE
        # Calculate total capacity per LUN for migration workload planning
        $diskDetails = Get-VM | Get-vmDisksDetailed
        $diskDetails | Group-Object LUNWWID |
            Select-Object Name,
                @{N='VMCount'; E={($_.Group | Select-Object VM -Unique).Count}},
                @{N='DiskCount'; E={$_.Count}},
                @{N='TotalCapacityGiB'; E={[math]::Round(($_.Group | Measure-Object CapacityGiB -Sum).Sum, 2)}} |
            Sort-Object TotalCapacityGiB -Descending |
            Format-Table -AutoSize

        Groups all VM disks by LUN WWID and calculates:
        - Number of unique VMs per LUN
        - Number of disks per LUN
        - Total allocated capacity per LUN
        Helps prioritize LUN migrations based on capacity and VM impact.

    .EXAMPLE
        # Identify datastores with multiple extents (spanned across multiple LUNs)
        $diskDetails = Get-VM | Get-vmDisksDetailed
        $diskDetails | Group-Object VM, VMDKName |
            Where-Object { $_.Count -gt 1 } |
            ForEach-Object {
                [PSCustomObject]@{
                    VM = $_.Group[0].VM
                    VMDKName = $_.Group[0].VMDKName
                    DataStore = $_.Group[0].DataStore
                    ExtentCount = $_.Count
                    LUNs = ($_.Group.LUNWWID -join '; ')
                }
            } | Format-Table -AutoSize

        Identifies VM disks on multi-extent datastores. These require special attention
        during migrations as they span multiple physical LUNs.

    .EXAMPLE
        # Export detailed disk inventory for migration documentation
        $diskDetails = Get-VM -Location "Production" | Get-vmDisksDetailed
        $diskDetails | Export-Excel -Path "C:\Reports\VM_Disk_LUN_Inventory.xlsx" `
            -WorksheetName "Disk_Inventory" `
            -TableName "DiskInventory" `
            -AutoSize `
            -FreezeTopRow `
            -AutoFilter

        Exports comprehensive disk and LUN inventory to Excel for migration planning.
        Includes filtering and sorting capabilities for offline analysis.
        Requires ImportExcel module: Install-Module ImportExcel

    .EXAMPLE
        # Find VMs with disks on datastores with low free space
        $diskDetails = Get-VM | Get-vmDisksDetailed
        $diskDetails | Where-Object { $_.DataStoreAllocation -gt 85 } |
            Select-Object VM, VMDKName, DataStore, DataStoreAllocation, DataStoreFreeGiB, LUNWWID |
            Sort-Object DataStoreAllocation -Descending |
            Format-Table -AutoSize

        Identifies VMs on datastores with over 85% allocation. Useful for prioritizing
        migrations to relieve capacity pressure on existing storage.

    .NOTES
        NAME:       Get-vmDisksDetailed
        AUTHOR:     Marc Mitsialis
        EMAIL:      marc.mitsialis@gmail.com
        LASTEDIT:   2026-01-27
        VERSION:    1.2.0
        CHANGELOG:
            1.2.0 - Added retry logic with exponential backoff for Get-Datastore API calls
                  - Handles transient network errors and vCenter API throttling automatically
                  - Retries up to 3 times with 2/4/8 second delays before failing
            1.1.1 - BUGFIX: Handle cases where Get-Datastore returns array instead of single object
                  - BUGFIX: Safe type casting for arithmetic operations to prevent method invocation errors
                  - Added error handling with try/catch to skip problematic disks without stopping execution
                  - Added warning messages for datastores that cannot be processed
            1.1.0 - Added distinct row per LUN extent for multi-extent datastores
                  - Improved performance by caching datastore lookups (6+ API calls → 1 per disk)
                  - Added division-by-zero protection for DataStoreAllocation calculation
            1.0.0 - Initial release with standardised coding practise.
    #>

    # NOTE # [PowerCLI Script to list VMs not specifically set to Thick Eager Zeroed](https://www.thelowercasew.com/powercli-script-to-list-vms-not-specifically-set-to-thick-eager-zeroed)
    # NOTE # [Useful PowerCLI cmdlets for managing hard disks | TechTarget](https://www.techtarget.com/searchvmware/tip/Useful-PowerCLI-cmdlets-for-managing-hard-disks)
    # NOTE # [Solved: Re: need to check multiwriter is enabled in VM - Page 2 - VMware Technology Network VMTN](https://communities.vmware.com/t5/VMware-PowerCLI-Discussions/need-to-check-multiwriter-is-enabled-in-VM/m-p/948381)

    [CmdletBinding()]
    param (
        # Input list of VMs
        [Parameter(Mandatory = $true, ValueFromPipeline = $true, ValueFromPipelineByPropertyName = $true )]
        [Object[]]$vms,
        # Run quietely
        [Parameter(Mandatory = $false, ValueFromPipeline = $true, ValueFromPipelineByPropertyName = $true)]
        [switch]
        $runQuiet = $false
    )

    begin {
        $vmDisksDetailed = @()
    }

    process {
        foreach ($vm in $vms) {
            switch ($runQuiet) {
                $true {  }
                Default {
                    $progressParameters = @{
                        activity        = "Get detailed VM Disks for : $vm"
                        percentComplete = $( $($vms.IndexOf($vm) + 1 ) / $($vms.Count) * 100 )
                    }
                    Write-Progress @progressParameters
                }
            }

            # Get all hard disks for this VM
            $vmDisks = Get-HardDisk -VM $vm

            # Process each disk individually to handle multi-extent datastores
            foreach ($disk in $vmDisks) {
                try {
                    # Cache datastore lookup to avoid repeated API calls (performance optimization)
                    # This single call replaces 6+ calls in the original Select-Object approach
                    # Retry logic added to handle transient network errors and API throttling
                    $datastores = $null
                    $maxRetries = 3
                    $retryCount = 0
                    $retryDelaySeconds = 2

                    while ($retryCount -lt $maxRetries -and $null -eq $datastores) {
                        try {
                            $datastores = @(Get-Datastore -Id $disk.ExtensionData.Backing.Datastore -ErrorAction Stop)
                        }
                        catch {
                            $retryCount++
                            if ($retryCount -lt $maxRetries) {
                                Write-Verbose "VM '$($vm.Name)' disk '$($disk.Name)': Retry $retryCount/$maxRetries after error: $($_.Exception.Message)"
                                Start-Sleep -Seconds $retryDelaySeconds
                                $retryDelaySeconds = $retryDelaySeconds * 2  # Exponential backoff
                            }
                            else {
                                # Final retry failed, re-throw to outer catch block
                                throw
                            }
                        }
                    }

                    # Handle case where Get-Datastore returns multiple datastores
                    # This can occur with RDMs, replicated VMs, or certain storage configurations
                    if ($datastores.Count -eq 0) {
                        Write-Warning "VM '$($vm.Name)' disk '$($disk.Name)': No datastore found for ID $($disk.ExtensionData.Backing.Datastore)"
                        continue
                    }

                    # If multiple datastores returned, use the first one and log a warning
                    $datastore = $datastores[0]
                    if ($datastores.Count -gt 1) {
                        Write-Verbose "VM '$($vm.Name)' disk '$($disk.Name)': Multiple datastores found, using first: $($datastore.Name)"
                    }

                    # Get all LUN WWIDs (Extents) for this datastore
                    # Most datastores have 1 extent, but some span multiple LUNs
                    $lunWWIDs = @()
                    if ($datastore.ExtensionData.Info.Vmfs.Extent.Diskname) {
                        $lunWWIDs = @($datastore.ExtensionData.Info.Vmfs.Extent.Diskname)
                    }

                    # Handle edge case: datastore with no extents (non-VMFS datastores like NFS, vSAN)
                    if ($lunWWIDs.Count -eq 0) {
                        $lunWWIDs = @($null)
                    }

                    # Create one record per LUN extent
                    # For LUN migrations: This allows filtering/grouping by specific LUNWWID
                    # Example: Single-extent datastore → 1 row, Multi-extent datastore → N rows
                    foreach ($lunWWID in $lunWWIDs) {
                        # Calculate datastore allocation percentage once with safe arithmetic
                        $dsAllocationPct = 0
                        if ($datastore.CapacityGB -is [double] -and $datastore.CapacityGB -gt 0) {
                            $capacityGB = [double]$datastore.CapacityGB
                            $freeSpaceGB = [double]$datastore.FreeSpaceGB
                            $usedGB = $capacityGB - $freeSpaceGB
                            $dsAllocationPct = [math]::Round(($usedGB / $capacityGB * 100), 2)
                        }

                        # Build custom object with all disk and datastore properties
                        $result = [PSCustomObject]@{
                            VM                     = $disk.Parent.Name
                            VMDKName               = $disk.Name
                            SCSIID                 = 'SCSI' + $disk.ExtensionData.ControllerKey + ':' + $disk.ExtensionData.UnitNumber
                            CapacityGiB            = $disk.CapacityGB
                            DiskType               = $disk.DiskType
                            StorageFormat          = $disk.StorageFormat
                            MultiWriter            = $disk.ExtensionData.Backing.Sharing
                            Persistence            = $disk.Persistence
                            Filename               = $disk.Filename
                            Key                    = $disk.ExtensionData.Key
                            DataStore              = $datastore.Name
                            DataStoreCapacityGiB   = $datastore.CapacityGB
                            DataStoreFreeGiB       = [math]::Round([double]$datastore.FreeSpaceGB, 2)
                            DataStoreAllocation    = $dsAllocationPct
                            LUNWWID                = $lunWWID  # Single LUN WWID per record
                        }

                        $vmDisksDetailed += $result
                    }
                }
                catch {
                    # Log errors but continue processing other disks
                    Write-Warning "VM '$($vm.Name)' disk '$($disk.Name)': Error processing disk - $($_.Exception.Message)"
                    Write-Verbose "Stack trace: $($_.ScriptStackTrace)"
                }
            }
        }
    }

    end {
        Return $vmDisksDetailed
    }
}

function Get-VmNicsInfo {
    <#
    .SYNOPSIS
        Retrieves network adapter information from VMware virtual machines

    .DESCRIPTION
        Collects detailed network adapter configuration from one or more VMware VMs,
        including adapter type, connection state, network assignments, and MAC addresses.

    .PARAMETER vms
        Array of VM objects to query for network adapter information

    .PARAMETER runQuiet
        Suppresses progress output when specified

    .EXAMPLE
        Get-VM "Server01" | Get-VmNicsInfo

        Retrieves network adapter information for Server01

    .EXAMPLE
        Get-VM | Get-VmNicsInfo -runQuiet

        Retrieves network adapter information for all VMs without progress output

    .NOTES
        NAME:       Get-VmNicsInfo
        AUTHOR:     Marc Mitsialis
        EMAIL:      marc.mitsialis@gmail.com
        LASTEDIT:   2024-12-06
        VERSION:    1.0.0
        CHANGELOG:
            1.0.0 - Initial release with standardised coding practise.
    #>
    [CmdletBinding()]
    param (
        # Input list of VMs
        [Parameter(Mandatory = $true, ValueFromPipeline = $true, ValueFromPipelineByPropertyName = $true )]
        [Object[]]$vms,
        # Run quietely
        [Parameter(Mandatory = $false, ValueFromPipeline = $true, ValueFromPipelineByPropertyName = $true)]
        [switch]
        $runQuiet = $false
    )

    begin {
        $vmNICsInfo = @()
    }

    process {
        foreach ( $vm in $vms ) {
            switch ($runQuiet) {
                $true {  }
                Default {
                    $progressParameters = @{
                        activity        = "Get VM NICs for: $vm"
                        percentComplete = $( $($vms.IndexOf($vm) + 1 ) / $($vms.Count) * 100 )
                    }
                    Write-Progress @progressParameters
                }
            }
            $nics = $vm | Get-NetworkAdapter
            foreach ($nic in $nics ) {
                $result = $nic | Select-Object -Property @{ N = 'Name'; E = { ( Get-VM -Id $nic.ParentID ).Name } },
                @{ N = 'NIC Name'  ; E = { $_.Name } },
                ConnectionState,
                @{ N = 'NIC Type'  ; E = { $_.Type } },
                @{ N = 'Connected PortGroup'  ; E = { $_.NetworkName } },
                @{ N = 'MACAddress'  ; E = { $nic.MacAddress } }
                $vmNICsInfo += $result
            }

        }

    }

    end {
        $vmNICsInfo = $vmNICsInfo | Sort-Object -Property Name, 'NIC Name'
        Return $vmNICsInfo
    }
}


function Export-VmDetails {
    <#
    .SYNOPSIS
        Exports VMware virtual machine details to Excel file

    .DESCRIPTION
        Collects comprehensive VM information and exports to an Excel workbook with
        separate worksheets for VM details, disks, NICs, and SCSI controllers.
        Requires the ImportExcel PowerShell module.

    .PARAMETER vms
        Array of VM objects to export details for

    .PARAMETER OutputFile
        Full path to the output Excel file

    .PARAMETER ShowInfo
        Opens the exported Excel file after creation

    .EXAMPLE
        Get-VM "Server01" | Export-VmDetails -OutputFile "C:\Reports\Server01.xlsx"

        Exports Server01 details to Excel file

    .EXAMPLE
        Get-VM | Export-VmDetails -OutputFile "C:\Reports\AllVMs.xlsx" -ShowInfo

        Exports all VM details to Excel and opens the file

    .NOTES
        NAME:       Export-VmDetails
        AUTHOR:     Marc Mitsialis
        EMAIL:      marc.mitsialis@gmail.com
        LASTEDIT:   2024-12-06
        VERSION:    1.0.0
        CHANGELOG:
            1.0.0 - Initial release with standardised coding practise.
    #>
    [CmdletBinding()]
    param (
        # Input list of VMs
        [Parameter(Mandatory = $true, ValueFromPipeline = $true, ValueFromPipelineByPropertyName = $true )]
        [Object[]]$vms,
        # Output report file full pathname
        [Parameter(ValueFromPipeline = $true, ValueFromPipelineByPropertyName = $true )]
        [string]$OutputFile,
        # Show output file
        [Parameter()]
        [Switch]$ShowInfo
    )

    begin {
        if ( ! $OutputFile ) {
            $OutputFile = Read-Host -Prompt 'Provide the full pathname for the output report? '
        }
        $moduleImportExcel = Get-Module -Name 'ImportExcel'
        if ( ! $moduleImportExcel ) {
            Import-Module -Name ImportExcel
        }
    }

    process {

        $VmDetails = Get-VmDetails -vms $vms
        $vmDisksDetailed = Get-vmDisksDetailed -vms $vms
        $VmNicsInfo = Get-VmNicsInfo -vms $vms

        if ( Test-Path -Path $OutputFile ) { Remove-Item -Path $OutputFile -Force }

        if ( $VmDetails) {
            $WorkSheetName = 'VM Details'
            $TableName = 'VM_Details'
            $VmDetails | Export-Excel -Path $OutputFile -WorksheetName $WorkSheetName -TableName $TableName -AutoSize
        }

        if ( $vmDisksDetailed ) {
            $WorkSheetName = 'VM Disks Detailed'
            $TableName = 'VM_Disks_Detailed'
            $vmDisksDetailed | Export-Excel -Path $OutputFile -WorksheetName $WorkSheetName -TableName $TableName -AutoSize
        }

        if ( $vmNICsInfo) {
            $WorkSheetName = 'VM NIC Info'
            $TableName = 'VM_NICS'
            $vmNICsInfo | Export-Excel -Path $OutputFile -WorksheetName $WorkSheetName -TableName $TableName -AutoSize
        }
    }

    end {
        Write-Host "Results exported into `"$OutputFile`" . "
        Write-Information "Results exported into `"$OutputFile`" . "
        switch ($ShowInfo) {
            $true {
                if ( $(Test-Path -Path 'C:\Program Files\Microsoft Office\root\Office16\EXCEL.EXE') -eq $true ) {
                    & 'C:\Program Files\Microsoft Office\root\Office16\EXCEL.EXE' "$OutputFile"
                }

            }
            Default {}
        }
    }
}

function Get-UnallocatedStorageLUNS {
    <#
    .SYNOPSIS
        Retrieves unallocated storage LUNs from VMware hosts

    .DESCRIPTION
        Identifies storage LUNs that are visible to VMware hosts but not yet
        allocated to datastores. Useful for discovering available storage capacity.

    .EXAMPLE
        Get-UnallocatedStorageLUNS

        Retrieves all unallocated storage LUNs from connected hosts

    .NOTES
        NAME:       Get-UnallocatedStorageLUNS
        AUTHOR:     Marc Mitsialis
        EMAIL:      marc.mitsialis@gmail.com
        LASTEDIT:   2024-12-06
        VERSION:    0.9.0
        CHANGELOG:
            0.9.0 - Initial release with standardised coding practise.
    #>
    # NOTE: In Developement
    [CmdletBinding()]
    param (

    )

    begin {


    }

    process {
        # Specify the cluster name
        # $clusterName = 'YourClusterName'

        # Get the cluster object
        # $cluster = Get-Cluster -Name $clusterName
        $clusters = Get-Cluster


        # if ($null -eq $cluster) {
        #     Write-Host 'Cluster not found!' -ForegroundColor Red
        #     Disconnect-VIServer -Confirm:$false
        #     return
        # }


        # Get the hosts in the cluster

        $hosts = foreach ( $cluster in $clusters ) {
            Get-Cluster -Name $cluster | Get-VMHost
        }


        # Initialize an array to store unused storage information
        $unusedStorageDevices = @()

        foreach ($host in $hosts) {
            # Get all storage devices visible to the host
            $storageDevices = Get-ScsiLun -VmHost $host -LunType 'disk'

            # Get all storage devices currently used by datastores
            $datastoreDevices = Get-Datastore -VMHost $host |
                Get-ScsiLun -VmHost $host -LunType 'disk' |
                Select-Object CanonicalName

            # Filter unused storage devices
            foreach ($device in $storageDevices) {
                if ($datastoreDevices -notcontains $device.CanonicalName) {
                    $unusedStorageDevices += [PSCustomObject]@{
                        HostName   = $host.Name
                        DeviceName = $device.CanonicalName
                        CapacityGB = [math]::Round($device.CapacityMB / 1024, 2)
                        Vendor     = $device.Vendor
                    }
                }
            }
        }

        # Display unused storage devices
        if ($unusedStorageDevices.Count -eq 0) {
            Write-Host 'No unused storage devices found in the cluster.' -ForegroundColor Green
        } else {
            $unusedStorageDevices | Format-Table -AutoSize
        }

    }

    end {

    }
}