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
        Retrieves detailed disk information from VMware virtual machines

    .DESCRIPTION
        Collects comprehensive and detailed disk configuration from one or more VMware VMs,
        including extended disk properties, SCSI addressing, and low-level configuration details.

    .PARAMETER vms
        Array of VM objects to query for detailed disk information

    .PARAMETER runQuiet
        Suppresses progress output when specified

    .EXAMPLE
        Get-VM "Server01" | Get-vmDisksDetailed

        Retrieves detailed disk information for Server01

    .EXAMPLE
        Get-VM | Get-vmDisksDetailed -runQuiet

        Retrieves detailed disk information for all VMs without progress output

    .NOTES
        NAME:       Get-vmDisksDetailed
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



            $vmDisks = Get-HardDisk -VM $vm
            $result = $vmDisks | Select-Object -Property @{ N = 'VM'; E = { $_.Parent.Name } },
            @{ N = 'VMDKName' ; Expression = { $_.Name } } ,
            @{ N = 'SCSIID'; E = { 'SCSI' + $_.ExtensionData.ControllerKey + ':' + $_.ExtensionData.UnitNumber } },
            @{ N = 'CapacityGiB'; E = { $_.CapacityGB } },
            DiskType,
            StorageFormat,
            @{ N = 'MultiWriter'; E = { $_.ExtensionData.Backing.Sharing } },
            Persistence,
            Filename,
            @{ N = 'Key'; E = { $_.ExtensionData.Key } },
            @{ N = 'DataStore' ; E = { $(Get-Datastore -Id $_.ExtensionData.Backing.Datastore).Name } },
            @{ N = 'DataStoreCapacityGiB' ; E = { $(Get-Datastore -Id $_.ExtensionData.Backing.Datastore).CapacityGB } },
            @{ N = 'DataStoreFreeGiB' ; E = {
                    [math]::round($(Get-Datastore -Id $_.ExtensionData.Backing.Datastore).FreeSpaceGB , 2)
                }
            },
            @{ N = 'DataStoreAllocation' ; E = {
                    [math]::Round(
                        ( ( $(Get-Datastore -Id $_.ExtensionData.Backing.Datastore).CapacityGB - `
                            $(Get-Datastore -Id $_.ExtensionData.Backing.Datastore).FreeSpaceGB
                        ) `
                            / ( $(Get-Datastore -Id $_.ExtensionData.Backing.Datastore).CapacityGB ) `
                            * 100
                            ) , 2  )
                }
            },
            @{ N = 'LUNWWID' ; E = {
                    $(Get-Datastore -Id $_.ExtensionData.Backing.Datastore).ExtensionData.Info.Vmfs.Extent.Diskname
                }
            }
            $vmDisksDetailed += $result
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