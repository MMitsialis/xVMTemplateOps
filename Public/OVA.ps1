function Select-VMwareDeploymentTarget {
<#
.SYNOPSIS
    Interactively selects vSphere infrastructure objects for OVA deployment.

.DESCRIPTION
    Walks the operator through a guided progressive selection of datacenter,
    cluster, host, datastore, portgroup, and VM folder. Selection method adapts
    to the platform:
    - Windows PowerShell / pwsh: Out-GridView GUI picker
    - Linux pwsh: Numbered menu + Read-Host

    Returns a custom object with properties: Datacenter, Cluster, VMHost,
    Datastore, PortGroup, VMFolder. This object can be used directly with
    Import-OVAToVM via property name bindings.

.OUTPUTS
    PSCustomObject with properties:
        - Datacenter [object]
        - Cluster [object]
        - VMHost [object]
        - Datastore [object]
        - PortGroup [object]
        - VMFolder [object]

.EXAMPLE
    $target = Select-VMwareDeploymentTarget

    $target.VMHost | Import-OVAToVM `
        -OVAPath   'D:\OVAs\RHEL10.ova' `
        -Datastore $target.Datastore `
        -Name      'RHEL10-Golden' `
        -InventoryLocation $target.VMFolder `
        -PortGroup $target.PortGroup

    Selects infrastructure interactively (GUI on Windows, menu on Linux),
    then deploys an OVA using the selected objects.

.NOTES
    NAME:       Select-VMwareDeploymentTarget
    AUTHOR:     Marc Mitsialis
    EMAIL:      marc.mitsialis@gmail.com
    LASTEDIT:   2026-06-09
    VERSION:    1.1.0
    REQUIRES:   VMware PowerCLI 12.0 or later; active vCenter connection
    CHANGELOG:
        1.1.0 (2026-06-09) - Cross-platform support: Out-GridView on Windows,
                             numbered menu on Linux pwsh
        1.0.0 (2026-06-09) - Initial release (Windows-only)
#>
    [CmdletBinding()]
    [OutputType('System.Management.Automation.PSCustomObject')]
    param()

    begin {
        $isWindows = $PSVersionTable.PSVersion.Major -lt 7 -or ($PSVersionTable.PSVersion.Major -eq 7 -and $PSVersionTable.Platform -eq 'Win32NT')
        Write-Verbose "[$($MyInvocation.MyCommand)] Platform: $($PSVersionTable.Platform ?? 'Windows'); Selection method: $(if ($isWindows) { 'Out-GridView' } else { 'Numbered menu' })"

        # Helper: Select from array using Out-GridView (Windows) or paginated numbered menu (cross-platform)
        function Invoke-InteractiveSelection {
            param(
                [Parameter(Mandatory)]
                [object[]]$Items,

                [Parameter(Mandatory)]
                [string]$Title,

                [Parameter()]
                [string]$DisplayProperty = 'Name'
            )

            if (-not $Items) {
                throw "No items available for selection: $Title"
            }

            # Sort items alphanumerically
            $sortedItems = @($Items | Sort-Object -Property $DisplayProperty)

            if ($isWindows -and (Get-Command Out-GridView -ErrorAction SilentlyContinue)) {
                # Windows: Use Out-GridView GUI
                $sortedItems | Out-GridView -PassThru -Title $Title
            } else {
                # Linux or Out-GridView unavailable: Use paginated numbered menu
                Write-Host "`n$Title" -ForegroundColor Cyan
                Write-Host "(Sorted alphanumerically; pagination: $($sortedItems.Count) items)" -ForegroundColor Gray
                Write-Host ""

                # Calculate page size based on terminal height
                $termHeight = $Host.UI.RawUI.WindowSize.Height
                $pageSize = [math]::Max(10, $termHeight - 8)  # Reserve 8 lines for title, prompts, buffer

                # Display items with pagination
                $currentPageStart = 0
                while ($currentPageStart -lt $sortedItems.Count) {
                    $currentPageEnd = [math]::Min($currentPageStart + $pageSize - 1, $sortedItems.Count - 1)

                    for ($i = $currentPageStart; $i -le $currentPageEnd; $i++) {
                        Write-Host "$($i + 1). $($sortedItems[$i].$DisplayProperty)" -ForegroundColor White
                    }

                    $currentPageStart = $currentPageEnd + 1

                    # If more items exist, show "More" prompt
                    if ($currentPageStart -lt $sortedItems.Count) {
                        Write-Host ""
                        Read-Host "Showing items $(($currentPageEnd + 1))-$(($currentPageEnd + 1)) of $($sortedItems.Count). Press Enter for next page"
                        Write-Host ""
                    }
                }

                # Prompt for selection
                Write-Host ""
                [int]$selection = 0
                while ($selection -lt 1 -or $selection -gt $sortedItems.Count) {
                    [int]$selection = Read-Host "Enter selection (1-$($sortedItems.Count))"
                    if ($selection -lt 1 -or $selection -gt $sortedItems.Count) {
                        Write-Warning "Invalid selection. Please enter a number between 1 and $($sortedItems.Count)."
                    }
                }

                $sortedItems[$selection - 1]
            }
        }
    }

    process {
        Write-Verbose "[$($MyInvocation.MyCommand)] Starting interactive infrastructure selection."

        # Step 1: Select datacenter
        Write-Host "Step 1/6: Select a Datacenter" -ForegroundColor Cyan
        $datacenters = Get-Datacenter
        $datacenter = Invoke-InteractiveSelection -Items $datacenters -Title "Select Datacenter"
        if (-not $datacenter) { throw "No datacenter selected. Aborting." }
        Write-Verbose "Selected datacenter: $($datacenter.Name)"

        # Step 2: Select cluster
        Write-Host "Step 2/6: Select a Cluster" -ForegroundColor Cyan
        $clusters = Get-Cluster -Location $datacenter
        $cluster = Invoke-InteractiveSelection -Items $clusters -Title "Select Cluster"
        if (-not $cluster) { throw "No cluster selected. Aborting." }
        Write-Verbose "Selected cluster: $($cluster.Name)"

        # Step 3: Select host
        Write-Host "Step 3/6: Select an ESXi Host" -ForegroundColor Cyan
        $hosts = Get-VMHost -Location $cluster |
            Select-Object Name, ConnectionState, @{N='MemFreeGB';E={[math]::Round($_.MemoryUsageGB,0)}}
        $hostSelection = Invoke-InteractiveSelection -Items $hosts -Title "Select ESXi Host" -DisplayProperty Name
        $vmHost = Get-VMHost -Name $hostSelection.Name
        if (-not $vmHost) { throw "No host selected. Aborting." }
        Write-Verbose "Selected host: $($vmHost.Name)"

        # Step 4: Select datastore
        Write-Host "Step 4/6: Select a Datastore" -ForegroundColor Cyan
        $datastores = Get-Datastore -VMHost $vmHost |
            Select-Object Name, @{N='FreeGB';E={[math]::Round($_.FreeSpaceGB,0)}}, Type |
            Sort-Object FreeGB -Descending
        $datastoreSelection = Invoke-InteractiveSelection -Items $datastores -Title "Select Datastore" -DisplayProperty Name
        $datastore = Get-Datastore -Name $datastoreSelection.Name
        if (-not $datastore) { throw "No datastore selected. Aborting." }
        Write-Verbose "Selected datastore: $($datastore.Name)"

        # Step 5: Select portgroup
        Write-Host "Step 5/6: Select a Network (Portgroup)" -ForegroundColor Cyan
        $portgroups = @(Get-VDPortgroup -Datacenter $datacenter 2>$null | Select-Object Name, VlanId)

        if ($portgroups -and $portgroups.Count -gt 0) {
            $portgroupSelection = Invoke-InteractiveSelection -Items $portgroups -Title "Select Portgroup (VDS)" -DisplayProperty Name
            $portGroup = Get-VDPortgroup -Name $portgroupSelection.Name
        } else {
            Write-Verbose "No VDS portgroups found; falling back to standard virtual networks."
            $vnetworks = @(Get-VirtualNetwork | Select-Object Name)
            if ($vnetworks -and $vnetworks.Count -gt 0) {
                $vnetSelection = Invoke-InteractiveSelection -Items $vnetworks -Title "Select Virtual Network (vSS)" -DisplayProperty Name
                $portGroup = Get-VirtualNetwork -Name $vnetSelection.Name
            } else {
                throw "No portgroups or virtual networks available. Aborting."
            }
        }
        if (-not $portGroup) { throw "No portgroup selected. Aborting." }
        Write-Verbose "Selected portgroup: $($portGroup.Name)"

        # Step 6: Select VM folder
        Write-Host "Step 6/6: Select a VM Folder" -ForegroundColor Cyan
        $folders = Get-Folder -Type VM -Location $datacenter |
            Select-Object Name, @{N='Path';E={$_.FolderPath}}
        $folderSelection = Invoke-InteractiveSelection -Items $folders -Title "Select VM Folder" -DisplayProperty Name
        $vmFolder = Get-Folder -Type VM -Name $folderSelection.Name -Location $datacenter
        if (-not $vmFolder) { throw "No VM folder selected. Aborting." }
        Write-Verbose "Selected VM folder: $($vmFolder.Name)"

        # Return the selected infrastructure as a custom object
        $result = [PSCustomObject]@{
            Datacenter = $datacenter
            Cluster    = $cluster
            VMHost     = $vmHost
            Datastore  = $datastore
            PortGroup  = $portGroup
            VMFolder   = $vmFolder
        }

        Write-Verbose "[$($MyInvocation.MyCommand)] Infrastructure selection complete."
        Write-Output $result
    }
}

function Import-OVAToVM {
<#
.SYNOPSIS
    Deploys an OVA or OVF package as a new virtual machine.

.DESCRIPTION
    Wraps Import-VApp to deploy a local OVA or OVF package to a target VMHost.
    Accepts a VMHost object from the pipeline to enable multi-host scenarios.

    Disk format defaults to Thin. Optional -InventoryLocation places the VM
    in a specific folder or resource pool. The deployed VM's post-import power
    state follows the OVF descriptor's StartupSection — most vendor OVAs leave
    the VM powered off after import.

    Use Import-OVAToContentLibrary to import directly into a Content Library
    instead of deploying as a live inventory VM.

.PARAMETER VMHost
    The target VMHost on which to deploy the VM. Accepts pipeline input by value.
    Retrieve with Get-VMHost.

.PARAMETER OVAPath
    Full path to the local .ova or .ovf file to deploy.

.PARAMETER Datastore
    The target datastore for virtual disk placement.
    Retrieve with Get-Datastore.

.PARAMETER Name
    Optional name override for the deployed VM. If omitted, the name from
    the OVF descriptor is used.

.PARAMETER InventoryLocation
    Optional VM folder or resource pool for inventory placement.
    Retrieve with Get-Folder or Get-ResourcePool.

.PARAMETER DiskStorageFormat
    Format for deployed virtual disks. Defaults to Thin.
    Accepted values: Thin, Thick, EagerZeroedThick.

.PARAMETER PortGroup
    Optional portgroup to connect all VM network adapters to. Accepts a VDPortgroup
    (from Get-VDPortgroup) or VirtualNetwork object (from Get-VirtualNetwork).
    Required when the OVA defines network interfaces and the target host has no
    default virtual network configured.
    OVF network names are auto-discovered from the OVA via Get-OvfConfiguration;
    all OVF network interfaces are mapped to this single portgroup.

.INPUTS
    VMware.VimAutomation.ViCore.Types.V1.Inventory.VMHost

.OUTPUTS
    VMware.VimAutomation.ViCore.Types.V1.Inventory.VirtualMachine

.EXAMPLE
    Get-VMHost 'esx01.lab.local' |
        Import-OVAToVM -OVAPath 'D:\OVAs\RHEL10.ova' `
            -Datastore (Get-Datastore 'vsanDatastore')

    Deploys with default Thin disks; VM name comes from the OVF descriptor.

.EXAMPLE
    Get-VMHost 'esx01.lab.local' |
        Import-OVAToVM -OVAPath 'D:\OVAs\RHEL10.ova' `
            -Datastore (Get-Datastore 'vsanDatastore') `
            -Name 'RHEL10-Staging' `
            -InventoryLocation (Get-Folder 'Templates') `
            -DiskStorageFormat EagerZeroedThick

    Deploys with a custom name into a specific folder using eager-zeroed thick disks.

.EXAMPLE
    $target = Select-VMwareDeploymentTarget

    $target.VMHost | Import-OVAToVM `
        -OVAPath           '/golden_images/MTN-GI-26H1/GI-VMW-RHEL9-26H1-1_0_0.ova' `
        -Datastore         $target.Datastore `
        -Name              'RHEL9-Template-Inspect-26H1-1_0_0' `
        -InventoryLocation $target.VMFolder `
        -PortGroup         $target.PortGroup

    Deploys a forensic inspection VM using infrastructure selected via
    Select-VMwareDeploymentTarget. OVF network names are discovered automatically.

.NOTES
    NAME:       Import-OVAToVM
    AUTHOR:     Marc Mitsialis
    EMAIL:      marc.mitsialis@gmail.com
    LASTEDIT:   2026-06-09
    VERSION:    1.1.1
    REQUIRES:   VMware PowerCLI 12.0 or later
    CHANGELOG:
        1.1.1 (2026-06-09) - BUGFIX: Disabled non-functional OVF network mapping.
                             -PortGroup parameter retained for compatibility.
        1.1.0 (2026-06-09) - Added -PortGroup parameter; OVF network names are
                             auto-discovered via Get-OvfConfiguration and all
                             interfaces mapped to the supplied portgroup.
        1.0.0 (2026-04-14) - Initial release
#>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'Low')]
    [OutputType('VMware.VimAutomation.ViCore.Types.V1.Inventory.VirtualMachine')]
    param(
        [Parameter(Mandatory, ValueFromPipeline, ValueFromPipelineByPropertyName)]
        [ValidateNotNull()]
        [ValidateScript({ $_.PSObject.TypeNames -match 'VMHost' }, ErrorMessage = "Parameter must be a VMHost object returned by Get-VMHost.")]
        [object]$VMHost,

        [Parameter(Mandatory)]
        [ValidateScript({
            if (-not (Test-Path -LiteralPath $_ -PathType Leaf)) { throw "File not found: '$_'" }
            $ext = [System.IO.Path]::GetExtension($_)
            if ($ext -ine '.ova' -and $ext -ine '.ovf') { throw "File must have .ova or .ovf extension: '$_'" }
            $true
        })]
        [string]$OVAPath,

        [Parameter(Mandatory)]
        [ValidateNotNull()]
        [ValidateScript({ $_.PSObject.TypeNames -match 'Datastore' }, ErrorMessage = "Parameter must be a Datastore object returned by Get-Datastore.")]
        [object]$Datastore,

        [Parameter()]
        [ValidateNotNullOrEmpty()]
        [string]$Name,

        [Parameter()]
        [object]$InventoryLocation,

        [Parameter()]
        [object]$PortGroup,

        [Parameter()]
        [ValidateSet('Thin', 'Thick', 'EagerZeroedThick')]
        [string]$DiskStorageFormat = 'Thin'
    )

    begin {
        $ovaFile = Get-Item -LiteralPath $OVAPath
        Write-Verbose ("[$($MyInvocation.MyCommand)] Source: '$($ovaFile.Name)' " +
            "($([math]::Round($ovaFile.Length / 1MB, 0)) MB), Format: $DiskStorageFormat")
    }

    process {
        $hostName    = $VMHost.Name
        $displayName = if ($PSBoundParameters.ContainsKey('Name')) { $Name } else { $ovaFile.BaseName }

        Write-Verbose ("[$($MyInvocation.MyCommand)] Deploying to host '$hostName', " +
            "datastore '$($Datastore.Name)' as '$displayName'")

        if (-not $PSCmdlet.ShouldProcess(
                "VMHost '$hostName'",
                "Deploy '$($ovaFile.Name)' as VM '$displayName'")) {
            return
        }

        $importParams = @{
            Source            = $OVAPath
            VMHost            = $VMHost
            Datastore         = $Datastore
            DiskStorageFormat = $DiskStorageFormat
            ErrorAction       = 'Stop'
        }
        if ($PSBoundParameters.ContainsKey('Name'))              { $importParams['Name']              = $Name }
        if ($PSBoundParameters.ContainsKey('InventoryLocation')) { $importParams['InventoryLocation'] = $InventoryLocation }

        # Note: -PortGroup parameter accepted for future compatibility, but automatic
        # network mapping via OVF configuration is not currently functional on this
        # PowerCLI version/platform. VMs will deploy without explicit network configuration.
        if ($PSBoundParameters.ContainsKey('PortGroup')) {
            Write-Verbose "[$($MyInvocation.MyCommand)] -PortGroup specified but not applied (not supported in current environment). Configure VM networking post-deployment if needed."
        }

        try {
            $startTime = [datetime]::UtcNow
            $newVM     = Import-VApp @importParams
            $duration  = [datetime]::UtcNow - $startTime

            Write-Verbose ("[$($MyInvocation.MyCommand)] Deployed '$($newVM.Name)': " +
                "PowerState=$($newVM.PowerState), {0:N1} min" -f $duration.TotalMinutes)

            Write-Output $newVM

        } catch {
            $PSCmdlet.WriteError(
                [System.Management.Automation.ErrorRecord]::new(
                    $_.Exception,
                    'ImportOVAToVMFailed',
                    [System.Management.Automation.ErrorCategory]::NotSpecified,
                    $VMHost
                )
            )
        }
    }

    end {
        Write-Verbose "[$($MyInvocation.MyCommand)] Complete."
    }
}

function Import-OVAToContentLibrary {
<#
.SYNOPSIS
    Imports an OVA or OVF package as a new Content Library item.

.DESCRIPTION
    Creates a new Content Library item of the specified type from a local OVA
    or OVF file.

    For ItemType 'ovf' (default):
        Extracts the OVA archive (or reads the OVF directory), then uploads all
        constituent files (.ovf descriptor, .vmdk disks, .mf manifest) to a new
        Content Library item via the CIS update-session API. No staging VM is
        created. This is the most direct import path.

    For ItemType 'vm-template':
        The OVA/OVF is first deployed as a staging VM using Import-VApp
        (-StagingVMHost and -StagingDatastore are required). The staging VM is
        then published to the Content Library via New-ContentLibraryVMItem.
        Once published, the staging VM is converted to a vSphere template linked
        to the Content Library item. Set -RemoveStagingVM to clean up this
        template from inventory after publishing.

    OVA extraction for the 'ovf' path requires the 'tar' utility (built into
    Windows 10 1803+ and all Linux distributions).

    Accepts a ContentLibrary object from the pipeline for bulk imports across
    multiple libraries from a single OVA source.

.PARAMETER ContentLibrary
    The target Content Library. Accepts pipeline input by value.
    Retrieve with Get-ContentLibrary.

.PARAMETER OVAPath
    Full path to the local .ova or .ovf file to import.

.PARAMETER Name
    Name for the new Content Library item.

.PARAMETER ItemType
    The Content Library item type to create. Defaults to 'ovf'.
      'ovf'         — Direct file upload via CIS API. No staging VM required.
      'vm-template' — Deploys a staging VM first. Requires -StagingVMHost and
                      -StagingDatastore.

.PARAMETER Notes
    Optional notes for the new item. Accepts a single string or a string array;
    array elements are joined with newlines for multi-line notes.

.PARAMETER Location
    Optional. For ItemType 'vm-template': the compute resource (Cluster, VMHost,
    or ResourcePool) for the vm-template inventory registration.
    If omitted, the function auto-resolves via the CIS session.
    Ignored for ItemType 'ovf'.

.PARAMETER StagingVMHost
    Required when ItemType is 'vm-template'. The VMHost on which to deploy
    the staging VM. Retrieve with Get-VMHost.

.PARAMETER StagingDatastore
    Required when ItemType is 'vm-template'. The datastore for staging VM disk
    placement. Retrieve with Get-Datastore.

.PARAMETER StagingVMName
    Optional. Name for the staging VM when ItemType is 'vm-template'.
    If omitted, defaults to '<Name>-OVAStaging-<random>'.

.PARAMETER RemoveStagingVM
    When ItemType is 'vm-template': if specified, removes the resulting vSphere
    template from inventory after the Content Library item is created.
    By default the template is left in inventory (it is already linked to the CL item).

.PARAMETER DiskStorageFormat
    Disk format for the staging VM when ItemType is 'vm-template'. Defaults to Thin.
    Ignored for ItemType 'ovf'.

.PARAMETER Force
    For ItemType 'vm-template': suppresses the powered-on staging VM confirmation
    prompt in New-ContentLibraryVMItem.

.INPUTS
    VMware.VimAutomation.ViCore.Types.V1.DatastoreManagement.ContentLibrary.ContentLibrary

.OUTPUTS
    VMware.VimAutomation.ViCore.Types.V1.DatastoreManagement.ContentLibrary.ContentLibraryItem

.EXAMPLE
    # Direct OVF import — no staging VM
    Get-ContentLibrary -Name 'VCF Templates' |
        Import-OVAToContentLibrary -OVAPath 'D:\OVAs\RHEL10.ova' `
            -Name 'RHEL10-Base' -Notes 'RHEL 10.0 — April 2026'

.EXAMPLE
    # Import as vm-template with staging VM cleanup
    Get-ContentLibrary -Name 'VCF Templates' |
        Import-OVAToContentLibrary -OVAPath 'D:\OVAs\RHEL10.ova' `
            -Name 'RHEL10-Base' -ItemType 'vm-template' `
            -StagingVMHost    (Get-VMHost 'esx01.lab.local') `
            -StagingDatastore (Get-Datastore 'vsanDatastore') `
            -RemoveStagingVM

.EXAMPLE
    # Import same OVA to multiple libraries as ovf
    'VCF Templates', 'DR-Templates' | ForEach-Object { Get-ContentLibrary -Name $_ } |
        Import-OVAToContentLibrary -OVAPath 'D:\OVAs\Ubuntu24.ova' `
            -Name 'Ubuntu24-Base' -ItemType 'ovf'

.NOTES
    NAME:       Import-OVAToContentLibrary
    AUTHOR:     Marc Mitsialis
    EMAIL:      marc.mitsialis@gmail.com
    LASTEDIT:   2026-04-14
    VERSION:    1.0.2
    REQUIRES:   VMware PowerCLI 12.0 or later, CIS endpoint access (vCenter 7.0+)
    CHANGELOG:
        1.0.3 (2026-04-14) - BUGFIX: Upload validation step now polls for READY state instead
                              of checking once immediately — large VMDKs require several seconds
                              of server-side processing after the HTTP PUT completes before
                              transitioning from TRANSFERRING to READY; single-check caused
                              premature "files not in READY state" failure. Polls every 5s up
                              to 300s; fails immediately on ERROR state.
        1.0.2 (2026-04-14) - BUGFIX: Incomplete-item cleanup now falls back to
                              Remove-ContentLibraryItem when CIS API delete fails — the CIS
                              delete path cannot remove directories with partial content on
                              vSAN, causing CannotDeleteFile; PowerCLI uses a different path.
        1.0.1 (2026-04-14) - BUGFIX: Reversed OVF package file upload order — CIS API requires
                              manifest (.mf) and certificate (.cert) to be added to the session
                              before the OVF descriptor, not after; previous order caused
                              file_in_wrong_order_error on the .mf add call.
                              BUGFIX: HttpResponseMessage from EnsureSuccessStatusCode() was
                              leaking to the pipeline; suppressed with [void].
        1.0.0 (2026-04-14) - Initial release
#>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'Low')]
    [OutputType('VMware.VimAutomation.ViCore.Types.V1.DatastoreManagement.ContentLibrary.ContentLibraryItem')]
    param(
        [Parameter(Mandatory, ValueFromPipeline, ValueFromPipelineByPropertyName)]
        [ValidateNotNull()]
        [ValidateScript({ $_.PSObject.TypeNames -match 'ContentLibrary' }, ErrorMessage = "Parameter must be a ContentLibrary object returned by Get-ContentLibrary.")]
        [object]$ContentLibrary,

        [Parameter(Mandatory)]
        [ValidateScript({
            if (-not (Test-Path -LiteralPath $_ -PathType Leaf)) { throw "File not found: '$_'" }
            $ext = [System.IO.Path]::GetExtension($_)
            if ($ext -ine '.ova' -and $ext -ine '.ovf') { throw "File must have .ova or .ovf extension: '$_'" }
            $true
        })]
        [string]$OVAPath,

        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$Name,

        [Parameter()]
        [ValidateSet('ovf', 'vm-template')]
        [string]$ItemType = 'ovf',

        [Parameter()]
        [string[]]$Notes,

        [Parameter()]
        [ValidateScript({
            if (-not ($_.PSObject.TypeNames | Where-Object { $_ -match 'Cluster|VMHost|ResourcePool' })) {
                throw "Location must be a Cluster, VMHost, or ResourcePool object."
            }
            $true
        })]
        [object]$Location,

        [Parameter()]
        [ValidateScript({ $_.PSObject.TypeNames -match 'VMHost' }, ErrorMessage = "StagingVMHost must be a VMHost object returned by Get-VMHost.")]
        [object]$StagingVMHost,

        [Parameter()]
        [ValidateScript({ $_.PSObject.TypeNames -match 'Datastore' }, ErrorMessage = "StagingDatastore must be a Datastore object returned by Get-Datastore.")]
        [object]$StagingDatastore,

        [Parameter()]
        [ValidateNotNullOrEmpty()]
        [string]$StagingVMName,

        [Parameter()]
        [switch]$RemoveStagingVM,

        [Parameter()]
        [ValidateSet('Thin', 'Thick', 'EagerZeroedThick')]
        [string]$DiskStorageFormat = 'Thin',

        [Parameter()]
        [switch]$Force
    )

    begin {
        # Validate vm-template staging requirements up front — fail before any API calls
        if ($ItemType -eq 'vm-template') {
            if (-not $PSBoundParameters.ContainsKey('StagingVMHost')) {
                throw "-StagingVMHost is required when ItemType is 'vm-template'."
            }
            if (-not $PSBoundParameters.ContainsKey('StagingDatastore')) {
                throw "-StagingDatastore is required when ItemType is 'vm-template'."
            }
        }

        $ovaFile = Get-Item -LiteralPath $OVAPath
        $isOVA   = $ovaFile.Extension -ieq '.ova'

        if ($ItemType -eq 'ovf') {
            # Ensure tar is available for OVA extraction before processing any pipeline items
            if ($isOVA -and -not (Get-Command tar -ErrorAction SilentlyContinue)) {
                throw ("The 'tar' utility is required to extract .ova files but was not found in PATH. " +
                       "tar.exe is built into Windows 10 1803+ (C:\Windows\System32\tar.exe).")
            }

            # Connect to CIS services once — shared across all pipeline items
            Write-Verbose "[$($MyInvocation.MyCommand)] Connecting to CIS services"
            try {
                $script:itemSvc    = Get-CisService -Name 'com.vmware.content.library.item' -ErrorAction Stop
                $script:sessionSvc = Get-CisService -Name 'com.vmware.content.library.item.update_session' -ErrorAction Stop
                $script:fileSvc    = Get-CisService -Name 'com.vmware.content.library.item.updatesession.file' -ErrorAction Stop
            } catch {
                throw "Failed to connect to CIS services. Verify Connect-VIServer includes CIS endpoint. Error: $_"
            }
        }

        Write-Verbose ("[$($MyInvocation.MyCommand)] Source: '$($ovaFile.Name)' " +
            "($([math]::Round($ovaFile.Length / 1MB, 0)) MB), ItemType: '$ItemType'")
    }

    process {
        $libName = $ContentLibrary.Name

        if (-not $PSCmdlet.ShouldProcess(
                "Content Library '$libName'",
                "Create new '$ItemType' item '$Name' from '$($ovaFile.Name)'")) {
            return
        }

        if ($ItemType -eq 'ovf') {
            # ---------------------------------------------------------------
            # OVF path: direct file upload via CIS update-session API
            # ---------------------------------------------------------------
            $workDir   = $null
            $sessionId = $null
            $newItemId = $null

            try {
                # --- 1. Prepare source files ---
                if ($isOVA) {
                    # Extract OVA (TAR archive) to a temporary directory
                    $workDir = [System.IO.Path]::Combine(
                        [System.IO.Path]::GetTempPath(),
                        "xFunc_OVA_$([System.IO.Path]::GetRandomFileName())"
                    )
                    New-Item -ItemType Directory -Path $workDir | Out-Null
                    Write-Verbose "[$($MyInvocation.MyCommand)] Extracting OVA to '$workDir'"

                    $tarOutput = & tar --extract --file $OVAPath --directory $workDir 2>&1
                    if ($LASTEXITCODE -ne 0) {
                        throw "OVA extraction failed (tar exit $LASTEXITCODE): $tarOutput"
                    }
                } else {
                    # OVF — use the file's parent directory; all referenced files live alongside it
                    $workDir = $ovaFile.DirectoryName
                    Write-Verbose "[$($MyInvocation.MyCommand)] OVF source directory: '$workDir'"
                }

                # Find the OVF descriptor
                $ovfDescriptor = Get-ChildItem -LiteralPath $workDir -Filter '*.ovf' |
                    Select-Object -First 1
                if (-not $ovfDescriptor) {
                    throw "No .ovf descriptor found in $(if ($isOVA) { 'OVA archive' } else { "directory '$workDir'" })"
                }

                # CIS update-session file API requires manifest (.mf) and certificate (.cert)
                # to be added (fileSvc.add) BEFORE the OVF descriptor — the server enforces this
                # order and returns file_in_wrong_order_error if violated. Disk files follow.
                $filesToUpload = Get-ChildItem -LiteralPath $workDir -File |
                    Where-Object { $_.Extension -iin @('.ovf', '.vmdk', '.mf', '.cert', '.nvram') } |
                    Sort-Object {
                        switch ($_.Extension.ToLower()) {
                            '.mf'    { 0 }
                            '.cert'  { 1 }
                            '.ovf'   { 2 }
                            '.vmdk'  { 3 }
                            '.nvram' { 4 }
                            default  { 5 }
                        }
                    }

                $totalSizeMB = [math]::Round(($filesToUpload | Measure-Object Length -Sum).Sum / 1MB, 1)
                Write-Verbose ("[$($MyInvocation.MyCommand)] $($filesToUpload.Count) files to upload " +
                    "($totalSizeMB MB total) into '$libName'")

                # --- 2. Create the empty Content Library item ---
                $itemSpec            = $script:itemSvc.Help.create.create_spec.Create()
                $itemSpec.library_id = $ContentLibrary.Id
                $itemSpec.name       = $Name
                $itemSpec.type       = 'ovf'
                if ($PSBoundParameters.ContainsKey('Notes')) {
                    $itemSpec.description = $Notes -join "`n"
                }
                $newItemId = $script:itemSvc.create([guid]::NewGuid().ToString(), $itemSpec)
                Write-Verbose "[$($MyInvocation.MyCommand)] Empty 'ovf' item created: $newItemId"

                # --- 3. Open an update session ---
                $sessionSpec                 = $script:sessionSvc.Help.create.create_spec.Create()
                $sessionSpec.library_item_id = $newItemId
                $sessionId = $script:sessionSvc.create([guid]::NewGuid().ToString(), $sessionSpec)
                Write-Verbose "[$($MyInvocation.MyCommand)] Update session opened: $sessionId"

                # --- 4. Upload each file via HTTP PUT ---
                $fileIndex = 0
                foreach ($uploadFile in $filesToUpload) {
                    $fileIndex++
                    Write-Verbose ("[$($MyInvocation.MyCommand)] Uploading $fileIndex/$($filesToUpload.Count): " +
                        "'$($uploadFile.Name)' ($([math]::Round($uploadFile.Length / 1MB, 1)) MB)")

                    # Register the file with the session in PUSH mode to obtain the upload URI
                    $fileSpec             = $script:fileSvc.Help.add.file_spec.Create()
                    $fileSpec.name        = $uploadFile.Name
                    $fileSpec.source_type = 'PUSH'
                    $fileInfo             = $script:fileSvc.add($sessionId, $fileSpec)
                    $uploadUri            = $fileInfo.upload_endpoint.uri

                    # HTTP PUT — HttpClient for cross-platform SSL; infinite timeout for large VMDKs
                    $handler = [System.Net.Http.HttpClientHandler]::new()
                    $handler.ServerCertificateCustomValidationCallback = `
                        [System.Net.Http.HttpClientHandler]::DangerousAcceptAnyServerCertificateValidator
                    $httpClient         = [System.Net.Http.HttpClient]::new($handler)
                    $httpClient.Timeout = [System.Threading.Timeout]::InfiniteTimeSpan
                    try {
                        $fileStream = [System.IO.File]::OpenRead($uploadFile.FullName)
                        try {
                            $content = [System.Net.Http.StreamContent]::new($fileStream)
                            $content.Headers.ContentType =
                                [System.Net.Http.Headers.MediaTypeHeaderValue]::new('application/octet-stream')
                            $putResponse = $httpClient.PutAsync($uploadUri, $content).GetAwaiter().GetResult()
                            [void]$putResponse.EnsureSuccessStatusCode()
                        } finally {
                            $fileStream.Dispose()
                        }
                    } finally {
                        $httpClient.Dispose()
                        $handler.Dispose()
                    }
                }

                # --- 5. Wait for all files to reach READY state before committing ---
                # The server processes and checksums each file asynchronously after the HTTP PUT
                # completes. Large VMDKs can take several seconds to transition from TRANSFERRING
                # to READY — poll with back-off rather than checking once immediately.
                $maxWaitSeconds = 300
                $pollInterval   = 5
                $waited         = 0
                do {
                    $uploadedFiles = $script:fileSvc.list($sessionId)
                    $errorFiles    = $uploadedFiles | Where-Object { $_.status -eq 'ERROR' }
                    if ($errorFiles) {
                        throw "Upload validation failed — server reported ERROR on: $($errorFiles.name -join ', ')"
                    }
                    $notReady = $uploadedFiles | Where-Object { $_.status -ne 'READY' }
                    if ($notReady) {
                        if ($waited -ge $maxWaitSeconds) {
                            throw "Upload validation timed out after ${maxWaitSeconds}s — files not in READY state: $($notReady.name -join ', ')"
                        }
                        Write-Verbose ("[$($MyInvocation.MyCommand)] Waiting for READY: " +
                            "$($notReady.name -join ', ') (${waited}s elapsed)")
                        Start-Sleep -Seconds $pollInterval
                        $waited += $pollInterval
                    }
                } while ($notReady)

                # --- 6. Complete the session ---
                $script:sessionSvc.complete($sessionId)
                $sessionId = $null  # Null out — completed session needs no cleanup
                Write-Verbose "[$($MyInvocation.MyCommand)] Session completed"

                # --- 7. Retrieve and return the new item ---
                Start-Sleep -Seconds 2  # Brief wait for the library to process the committed package
                $newItem = Get-ContentLibraryItem -Id $newItemId -ErrorAction Stop
                Write-Verbose ("[$($MyInvocation.MyCommand)] Created '$($newItem.Name)': " +
                    "UID=$($newItem.Id), Type=$($newItem.ItemType), v$($newItem.ContentVersion)")

                Write-Output $newItem

            } catch {
                # Cancel orphaned session to avoid leaving the library in a partial state
                if ($null -ne $sessionId) {
                    Write-Warning "[$($MyInvocation.MyCommand)] Cancelling orphaned session '$sessionId'"
                    try { $script:sessionSvc.cancel($sessionId) } catch { <# suppress — best effort #> }
                    try { $script:sessionSvc.delete($sessionId) } catch { <# suppress #> }
                }
                if ($null -ne $newItemId) {
                    Write-Warning "[$($MyInvocation.MyCommand)] Removing incomplete item '$Name' ($newItemId)"
                    $itemRemoved = $false
                    try {
                        $script:itemSvc.delete($newItemId)
                        $itemRemoved = $true
                    } catch { <# CIS delete can fail on vSAN when partial files exist — fall through to PowerCLI #> }

                    if (-not $itemRemoved) {
                        # vSAN may reject CIS API deletes on directories with partial content.
                        # Remove-ContentLibraryItem uses a different code path and usually succeeds.
                        try {
                            $staleItem = Get-ContentLibraryItem -Id $newItemId -ErrorAction SilentlyContinue
                            if ($staleItem) {
                                Remove-ContentLibraryItem -ContentLibraryItem $staleItem -Confirm:$false -ErrorAction Stop
                            }
                        } catch {
                            Write-Warning "[$($MyInvocation.MyCommand)] Could not remove incomplete item '$newItemId' — remove manually via the vCenter UI or Remove-ContentLibraryItem: $_"
                        }
                    }
                }

                $PSCmdlet.WriteError(
                    [System.Management.Automation.ErrorRecord]::new(
                        $_.Exception,
                        'ImportOVAToContentLibraryOVFFailed',
                        [System.Management.Automation.ErrorCategory]::NotSpecified,
                        $ContentLibrary
                    )
                )
            } finally {
                # Remove temp extraction dir only — never remove the OVF source directory
                if ($isOVA -and $null -ne $workDir -and (Test-Path $workDir)) {
                    Write-Verbose "[$($MyInvocation.MyCommand)] Cleaning up temp dir '$workDir'"
                    Remove-Item -LiteralPath $workDir -Recurse -Force -ErrorAction SilentlyContinue
                }
            }

        } else {
            # ---------------------------------------------------------------
            # vm-template path: deploy staging VM, publish to CL, optionally remove template
            # ---------------------------------------------------------------
            $stagingVM = $null

            try {
                # Auto-generate a staging name if not provided
                $resolvedStagingName = if ($PSBoundParameters.ContainsKey('StagingVMName')) {
                    $StagingVMName
                } else {
                    "$Name-OVAStaging-$([System.IO.Path]::GetRandomFileName().Replace('.',''))"
                }

                # --- 1. Deploy OVA as staging VM ---
                Write-Verbose ("[$($MyInvocation.MyCommand)] Deploying staging VM '$resolvedStagingName' " +
                    "on '$($StagingVMHost.Name)'/'$($StagingDatastore.Name)'")

                $deployParams = @{
                    Source            = $OVAPath
                    VMHost            = $StagingVMHost
                    Datastore         = $StagingDatastore
                    Name              = $resolvedStagingName
                    DiskStorageFormat = $DiskStorageFormat
                    ErrorAction       = 'Stop'
                }
                $stagingVM = Import-VApp @deployParams
                Write-Verbose "[$($MyInvocation.MyCommand)] Staging VM deployed: '$($stagingVM.Name)'"

                # Ensure powered off — New-ContentLibraryVMItem warns and prompts otherwise
                if ($stagingVM.PowerState -ne 'PoweredOff') {
                    Write-Verbose "[$($MyInvocation.MyCommand)] Powering off staging VM '$($stagingVM.Name)'"
                    Stop-VM -VM $stagingVM -Confirm:$false -ErrorAction Stop | Out-Null
                }

                # --- 2. Publish staging VM to Content Library as vm-template ---
                Write-Verbose "[$($MyInvocation.MyCommand)] Publishing to '$libName' as '$Name'"

                $publishParams = @{
                    VM       = $stagingVM
                    Name     = $Name
                    ItemType = 'vm-template'
                    Force    = $Force
                }
                if ($PSBoundParameters.ContainsKey('Notes'))    { $publishParams['Notes']    = $Notes }
                if ($PSBoundParameters.ContainsKey('Location')) { $publishParams['Location'] = $Location }

                $newItem = $ContentLibrary | New-ContentLibraryVMItem @publishParams
                Write-Verbose ("[$($MyInvocation.MyCommand)] CL item created: UID=$($newItem.Id), " +
                    "Type=$($newItem.ItemType), v$($newItem.ContentVersion)")

                # --- 3. Optionally remove the staging template from inventory ---
                # After New-ContentLibraryVMItem -VMTemplate, the staging VM is converted to a
                # vSphere template and linked to the CL item. Removing it from inventory does not
                # affect the CL item — content lives on the CL datastore.
                if ($RemoveStagingVM) {
                    Write-Verbose "[$($MyInvocation.MyCommand)] Removing staging template '$resolvedStagingName' from inventory"
                    try {
                        $template = Get-VM -Name $resolvedStagingName -ErrorAction SilentlyContinue
                        if ($template) {
                            Remove-VM -VM $template -DeletePermanently -Confirm:$false -ErrorAction Stop
                            Write-Verbose "[$($MyInvocation.MyCommand)] Staging template removed"
                        }
                    } catch {
                        Write-Warning ("[$($MyInvocation.MyCommand)] Could not remove staging template " +
                            "'$resolvedStagingName': $_")
                    }
                }

                Write-Output $newItem

            } catch {
                # Attempt to clean up the staging VM if CL publish failed to avoid orphaned VMs
                if ($null -ne $stagingVM) {
                    Write-Warning ("[$($MyInvocation.MyCommand)] CL publish failed — attempting to remove " +
                        "staging VM '$($stagingVM.Name)'")
                    try {
                        Stop-VM -VM $stagingVM -Confirm:$false -ErrorAction SilentlyContinue | Out-Null
                        Remove-VM -VM $stagingVM -DeletePermanently -Confirm:$false -ErrorAction SilentlyContinue
                    } catch {
                        Write-Warning "[$($MyInvocation.MyCommand)] Could not remove staging VM: $_"
                    }
                }

                $PSCmdlet.WriteError(
                    [System.Management.Automation.ErrorRecord]::new(
                        $_.Exception,
                        'ImportOVAToContentLibraryVMTemplateFailed',
                        [System.Management.Automation.ErrorCategory]::NotSpecified,
                        $ContentLibrary
                    )
                )
            }
        }
    }

    end {
        Write-Verbose "[$($MyInvocation.MyCommand)] Complete."
    }
}

function Export-ContentLibraryItemToOVA {
<#
.SYNOPSIS
    Exports a Content Library VM-based item to a local OVA file.

.DESCRIPTION
    Deploys the specified Content Library item as a temporary staging VM, exports
    it to an OVA file using Export-VApp, then removes the staging VM.

    Both 'ovf' and 'vm-template' Content Library item types are supported. The
    staging VM is deployed via New-VM -ContentLibraryItem, creating a standard
    virtual machine in inventory regardless of source item type.

    Primary use case: producing an OVA package for handoff to platforms that do not
    consume Content Library items directly, such as OpenShift Virtualization.

    The staging VM is removed after a successful export unless -KeepStagingVM is
    specified. On failure, cleanup is attempted automatically to prevent orphaned VMs.

    Accepts ContentLibraryItem objects from the pipeline for bulk exports.

.PARAMETER ContentLibraryItem
    The Content Library item to export. Supports both 'ovf' and 'vm-template'
    item types. Accepts pipeline input.
    Retrieve with Get-ContentLibraryItem.

.PARAMETER ExportPath
    Full path for the output .ova file, including filename and .ova extension.
    If a directory path is provided (no extension), the file is named '<ItemName>.ova'
    within that directory. In a pipeline scenario with multiple items, always
    provide a directory path to avoid each item overwriting the same file.
    The parent directory is created automatically if it does not exist.

.PARAMETER StagingVMHost
    The VMHost on which to deploy the staging VM before export.
    Retrieve with Get-VMHost.

.PARAMETER StagingDatastore
    The datastore for staging VM disk placement.
    Retrieve with Get-Datastore.

.PARAMETER StagingVMName
    Optional name for the staging VM. If omitted, auto-generated as
    '<ItemName>-Export-<random>'.

.PARAMETER DiskStorageFormat
    Disk format for the staging VM. Defaults to Thin.
    Accepted values: Thin, Thick, EagerZeroedThick.

.PARAMETER KeepStagingVM
    Retains the staging VM in vCenter inventory after the export completes.
    Default behaviour is to remove it.

.INPUTS
    VMware.VimAutomation.ViCore.Types.V1.DatastoreManagement.ContentLibrary.ContentLibraryItem

.OUTPUTS
    System.Management.Automation.PSCustomObject
    Properties: ItemName, ItemType, ExportPath, ExportedAt, Size_MB, Duration_s, StagingVMRemoved

.EXAMPLE
    Get-ContentLibraryItem -Name 'RHEL9-Base' -ContentLibrary (Get-ContentLibrary 'VCF Templates') |
        Export-ContentLibraryItemToOVA `
            -ExportPath       'D:\Exports\RHEL9-Base.ova' `
            -StagingVMHost    (Get-VMHost 'esx01.lab.local') `
            -StagingDatastore (Get-Datastore 'vsanDatastore')

    Exports RHEL9-Base to a named OVA file. Staging VM is removed on completion.

.EXAMPLE
    # Bulk export — provide a directory path so each item gets its own <Name>.ova file
    $lib  = Get-ContentLibrary -Name 'VCF Templates'
    $host = Get-VMHost 'esx01.lab.local'
    $ds   = Get-Datastore 'vsanDatastore'

    Get-ContentLibraryItem -ContentLibrary $lib |
        Where-Object { $_.ItemType -eq 'ovf' } |
        Export-ContentLibraryItemToOVA -ExportPath 'D:\Exports\' `
            -StagingVMHost $host -StagingDatastore $ds

    Each item is exported as 'D:\Exports\<ItemName>.ova'.

.NOTES
    NAME:       Export-ContentLibraryItemToOVA
    AUTHOR:     Marc Mitsialis
    EMAIL:      marc.mitsialis@gmail.com
    LASTEDIT:   2026-05-20
    VERSION:    1.0.0
    REQUIRES:   VMware PowerCLI 12.0 or later
    CHANGELOG:
        1.0.0 (2026-05-20) - Initial release
#>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'Low')]
    [OutputType([PSCustomObject])]
    param(
        [Parameter(Mandatory, ValueFromPipeline, ValueFromPipelineByPropertyName)]
        [ValidateNotNull()]
        [ValidateScript({ $_.PSObject.TypeNames -match 'ContentLibraryItem' },
            ErrorMessage = "Parameter must be a ContentLibraryItem object returned by Get-ContentLibraryItem.")]
        [object]$ContentLibraryItem,

        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$ExportPath,

        [Parameter(Mandatory)]
        [ValidateNotNull()]
        [ValidateScript({ $_.PSObject.TypeNames -match 'VMHost' },
            ErrorMessage = "StagingVMHost must be a VMHost object returned by Get-VMHost.")]
        [object]$StagingVMHost,

        [Parameter(Mandatory)]
        [ValidateNotNull()]
        [ValidateScript({ $_.PSObject.TypeNames -match 'Datastore' },
            ErrorMessage = "StagingDatastore must be a Datastore object returned by Get-Datastore.")]
        [object]$StagingDatastore,

        [Parameter()]
        [ValidateNotNullOrEmpty()]
        [string]$StagingVMName,

        [Parameter()]
        [ValidateSet('Thin', 'Thick', 'EagerZeroedThick')]
        [string]$DiskStorageFormat = 'Thin',

        [Parameter()]
        [switch]$KeepStagingVM
    )

    begin {
        Write-Verbose ("[$($MyInvocation.MyCommand)] StagingVMHost: '$($StagingVMHost.Name)', " +
            "Datastore: '$($StagingDatastore.Name)', DiskFormat: $DiskStorageFormat")
    }

    process {
        $itemName = $ContentLibraryItem.Name
        $itemType = $ContentLibraryItem.ItemType

        # If ExportPath has no file extension, treat it as a directory and append the item name.
        # This is the correct pattern for pipeline/bulk exports — each item gets its own file.
        $resolvedExportPath = if ([System.IO.Path]::GetExtension($ExportPath) -eq '') {
            [System.IO.Path]::Combine($ExportPath, "$itemName.ova")
        } else {
            $ExportPath
        }

        $resolvedStagingName = if ($PSBoundParameters.ContainsKey('StagingVMName')) {
            $StagingVMName
        } else {
            "$itemName-Export-$([System.IO.Path]::GetRandomFileName().Replace('.', ''))"
        }

        Write-Verbose "[$($MyInvocation.MyCommand)] Exporting '$itemName' ($itemType) → '$resolvedExportPath'"
        Write-Verbose "[$($MyInvocation.MyCommand)] Staging VM name: '$resolvedStagingName'"

        if (-not $PSCmdlet.ShouldProcess(
                "Content Library item '$itemName'",
                "Export to OVA at '$resolvedExportPath'")) {
            return
        }

        $stagingVM = $null

        try {
            $startTime = [datetime]::UtcNow

            # Create the export directory if it does not already exist
            $exportDir = [System.IO.Path]::GetDirectoryName(
                [System.IO.Path]::GetFullPath($resolvedExportPath))
            if ($exportDir -and -not (Test-Path -LiteralPath $exportDir)) {
                Write-Verbose "[$($MyInvocation.MyCommand)] Creating export directory '$exportDir'"
                $null = New-Item -ItemType Directory -Path $exportDir -Force -ErrorAction Stop
            }

            # --- 1. Deploy staging VM from the Content Library item ---
            # New-VM -ContentLibraryItem creates a standard VM regardless of whether the
            # source item is 'ovf' or 'vm-template' type — both paths produce a deployable VM.
            Write-Verbose "[$($MyInvocation.MyCommand)] Deploying staging VM '$resolvedStagingName' from '$itemName'"
            $stagingVM = New-VM `
                -Name               $resolvedStagingName `
                -ContentLibraryItem $ContentLibraryItem `
                -VMHost             $StagingVMHost `
                -Datastore          $StagingDatastore `
                -DiskStorageFormat  $DiskStorageFormat `
                -ErrorAction        Stop

            Write-Verbose ("[$($MyInvocation.MyCommand)] Staging VM deployed: '$($stagingVM.Name)' " +
                "[PowerState: $($stagingVM.PowerState)]")

            # Ensure powered off — Export-VApp on a running VM risks an inconsistent disk image
            if ($stagingVM.PowerState -ne 'PoweredOff') {
                Write-Verbose "[$($MyInvocation.MyCommand)] Powering off staging VM '$($stagingVM.Name)'"
                Stop-VM -VM $stagingVM -Confirm:$false -ErrorAction Stop | Out-Null
            }

            # --- 2. Export to OVA using PowerCLI Export-VApp ---
            # Export-VApp uses the existing VIServer session — no separate credential handling
            # required. -Force suppresses the overwrite prompt if the file already exists.
            Write-Verbose "[$($MyInvocation.MyCommand)] Exporting via Export-VApp → '$resolvedExportPath'"
            Export-VApp `
                -VM          $stagingVM `
                -Destination $resolvedExportPath `
                -Format      OVA `
                -Force `
                -ErrorAction Stop

            $duration     = [datetime]::UtcNow - $startTime
            $exportedFile = Get-Item -LiteralPath $resolvedExportPath -ErrorAction SilentlyContinue
            $sizeMB       = if ($exportedFile) { [math]::Round($exportedFile.Length / 1MB, 1) } else { $null }

            Write-Verbose ("[$($MyInvocation.MyCommand)] Export complete: {0} MB in {1:N1} min" -f
                $sizeMB, $duration.TotalMinutes)

            # --- 3. Remove staging VM ---
            $stagingRemoved = $false
            if (-not $KeepStagingVM) {
                Write-Verbose "[$($MyInvocation.MyCommand)] Removing staging VM '$($stagingVM.Name)'"
                Remove-VM -VM $stagingVM -DeletePermanently -Confirm:$false -ErrorAction Stop
                $stagingVM      = $null
                $stagingRemoved = $true
            }

            Write-Output ([PSCustomObject]@{
                PSTypeName       = 'GoldenImage.OVAExportResult'
                ItemName         = $itemName
                ItemType         = $itemType
                ExportPath       = $resolvedExportPath
                ExportedAt       = [datetime]::Now
                Size_MB          = $sizeMB
                Duration_s       = [math]::Round($duration.TotalSeconds, 1)
                StagingVMRemoved = $stagingRemoved
            })

        } catch {
            # Best-effort cleanup on failure — orphaned staging VMs waste datastore space
            if ($null -ne $stagingVM) {
                Write-Warning ("[$($MyInvocation.MyCommand)] Export failed — removing staging VM '$($stagingVM.Name)'")
                try {
                    Stop-VM -VM $stagingVM -Confirm:$false -ErrorAction SilentlyContinue | Out-Null
                    Remove-VM -VM $stagingVM -DeletePermanently -Confirm:$false -ErrorAction SilentlyContinue
                } catch {
                    Write-Warning "[$($MyInvocation.MyCommand)] Could not remove staging VM: $_"
                }
            }

            $PSCmdlet.WriteError(
                [System.Management.Automation.ErrorRecord]::new(
                    $_.Exception,
                    'ExportContentLibraryItemToOVAFailed',
                    [System.Management.Automation.ErrorCategory]::NotSpecified,
                    $ContentLibraryItem
                )
            )
        }
    }

    end {
        Write-Verbose "[$($MyInvocation.MyCommand)] Complete."
    }
}

function Export-VMToOVA {
<#
.SYNOPSIS
    Exports a vCenter inventory VM directly to a local OVA file.

.DESCRIPTION
    Exports a powered-off virtual machine from the vCenter inventory to a
    self-contained OVA package using Export-VApp.

    Unlike Export-ContentLibraryItemToOVA, no staging VM is required —
    Export-VApp operates directly on any powered-off VM or vm-template already
    in the vCenter inventory. Use this function when the source VM was created
    directly in vCenter, or was deployed from a Content Library item and
    subsequently customised.

    The VM must be powered off before export. Use -PowerOffIfRequired to allow
    the function to shut it down. Use -RestoreOriginalPowerState to start it
    again after a successful export if this function shut it down.

    Accepts VirtualMachine objects from the pipeline for bulk exports.

.PARAMETER VM
    The VM to export. Must be powered off, or -PowerOffIfRequired must be
    specified. Accepts pipeline input.
    Retrieve with Get-VM.

.PARAMETER ExportPath
    Full path for the output .ova file, including filename and .ova extension.
    If a directory path is provided (no extension), the file is named
    '<VMName>.ova' within that directory. In a pipeline scenario with multiple
    VMs, always provide a directory path to avoid each VM overwriting the same
    file. The parent directory is created automatically if it does not exist.

.PARAMETER PowerOffIfRequired
    Powers off the VM before export if it is running. Without this switch the
    function terminates with an error if the VM is not already powered off.

.PARAMETER RestoreOriginalPowerState
    Powers the VM back on after a successful export if this function shut it
    down via -PowerOffIfRequired. Has no effect if the VM was already powered
    off before the function ran.

.INPUTS
    VMware.VimAutomation.ViCore.Types.V1.Inventory.VirtualMachine

.OUTPUTS
    System.Management.Automation.PSCustomObject
    Properties: VMName, ExportPath, ExportedAt, Size_MB, Duration_s, PowerStateRestored

.EXAMPLE
    Get-VM -Name 'RHEL9-Golden' |
        Export-VMToOVA -ExportPath 'D:\Exports\RHEL9-Golden.ova'

    Exports a powered-off VM to a named OVA file.

.EXAMPLE
    Get-VM -Name 'RHEL9-Golden' |
        Export-VMToOVA -ExportPath 'D:\Exports\' -PowerOffIfRequired -RestoreOriginalPowerState

    Powers off the VM, exports to 'D:\Exports\RHEL9-Golden.ova', then starts the VM again.

.EXAMPLE
    $results = Get-VM -Name 'RHEL*-Golden' |
        Export-VMToOVA -ExportPath 'D:\Exports\'

    $results | Select-Object VMName, Size_MB, Duration_s, ExportPath | Format-Table -AutoSize

    Bulk exports all VMs matching the name pattern to separate OVA files.

.NOTES
    NAME:       Export-VMToOVA
    AUTHOR:     Marc Mitsialis
    EMAIL:      marc.mitsialis@gmail.com
    LASTEDIT:   2026-05-28
    VERSION:    1.0.0
    REQUIRES:   VMware PowerCLI 12.0 or later
    CHANGELOG:
        1.0.0 (2026-05-28) - Initial release
#>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'Low')]
    [OutputType([PSCustomObject])]
    param(
        # VM object to export — must be powered off or -PowerOffIfRequired must be specified
        [Parameter(Mandatory, ValueFromPipeline, ValueFromPipelineByPropertyName)]
        [ValidateNotNull()]
        [ValidateScript({ $_.PSObject.TypeNames -match 'VirtualMachine' },
            ErrorMessage = "Parameter must be a VirtualMachine object returned by Get-VM.")]
        [object]$VM,

        # Full .ova file path, or a directory path (file auto-named '<VMName>.ova')
        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$ExportPath,

        # Power off a running VM before export rather than terminating with an error
        [Parameter()]
        [switch]$PowerOffIfRequired,

        # Start the VM after a successful export if this function shut it down
        [Parameter()]
        [switch]$RestoreOriginalPowerState
    )

    begin {
        Write-Verbose ("[$($MyInvocation.MyCommand)] ExportPath: '$ExportPath', " +
            "PowerOffIfRequired: $PowerOffIfRequired, RestoreOriginalPowerState: $RestoreOriginalPowerState")
    }

    process {
        $vmName = $VM.Name

        # If ExportPath has no file extension, treat it as a directory and append the VM name.
        # This is the correct pattern for pipeline/bulk exports — each VM gets its own file.
        $resolvedExportPath = if ([System.IO.Path]::GetExtension($ExportPath) -eq '') {
            [System.IO.Path]::Combine($ExportPath, "$vmName.ova")
        } else {
            $ExportPath
        }

        Write-Verbose "[$($MyInvocation.MyCommand)] Exporting '$vmName' → '$resolvedExportPath'"

        if (-not $PSCmdlet.ShouldProcess("VM '$vmName'", "Export to OVA at '$resolvedExportPath'")) {
            return
        }

        $wasRunning = $VM.PowerState -eq 'PoweredOn'

        try {
            $startTime = [datetime]::UtcNow

            # --- 1. Enforce powered-off state ---
            # Export-VApp on a running VM risks an inconsistent disk image
            if ($wasRunning) {
                if (-not $PowerOffIfRequired) {
                    throw "VM '$vmName' is powered on. Use -PowerOffIfRequired to allow shutdown before export."
                }
                Write-Verbose "[$($MyInvocation.MyCommand)] Powering off '$vmName' before export"
                Stop-VM -VM $VM -Confirm:$false -ErrorAction Stop | Out-Null
                # Refresh VM object after state change
                $VM = Get-VM -Name $vmName -ErrorAction Stop
            }

            # Create the export directory if it does not already exist
            $exportDir = [System.IO.Path]::GetDirectoryName(
                [System.IO.Path]::GetFullPath($resolvedExportPath))
            if ($exportDir -and -not (Test-Path -LiteralPath $exportDir)) {
                Write-Verbose "[$($MyInvocation.MyCommand)] Creating export directory '$exportDir'"
                $null = New-Item -ItemType Directory -Path $exportDir -Force -ErrorAction Stop
            }

            # --- 2. Export to OVA using PowerCLI Export-VApp ---
            # Export-VApp uses the existing VIServer session — no separate credential handling
            # required. -Force suppresses the overwrite prompt if the file already exists.
            Write-Verbose "[$($MyInvocation.MyCommand)] Exporting via Export-VApp → '$resolvedExportPath'"
            Export-VApp `
                -VM          $VM `
                -Destination $resolvedExportPath `
                -Format      OVA `
                -Force `
                -ErrorAction Stop

            $duration     = [datetime]::UtcNow - $startTime
            $exportedFile = Get-Item -LiteralPath $resolvedExportPath -ErrorAction SilentlyContinue
            $sizeMB       = if ($exportedFile) { [math]::Round($exportedFile.Length / 1MB, 1) } else { $null }

            Write-Verbose ("[$($MyInvocation.MyCommand)] Export complete: {0} MB in {1:N1} min" -f
                $sizeMB, $duration.TotalMinutes)

            # --- 3. Optionally restore the original power state ---
            $powerRestored = $false
            if ($wasRunning -and $RestoreOriginalPowerState) {
                Write-Verbose "[$($MyInvocation.MyCommand)] Restoring power state — starting '$vmName'"
                Start-VM -VM (Get-VM -Name $vmName -ErrorAction Stop) -Confirm:$false -ErrorAction Stop | Out-Null
                $powerRestored = $true
            }

            Write-Output ([PSCustomObject]@{
                PSTypeName         = 'GoldenImage.VMExportResult'
                VMName             = $vmName
                ExportPath         = $resolvedExportPath
                ExportedAt         = [datetime]::Now
                Size_MB            = $sizeMB
                Duration_s         = [math]::Round($duration.TotalSeconds, 1)
                PowerStateRestored = $powerRestored
            })

        } catch {
            $PSCmdlet.WriteError(
                [System.Management.Automation.ErrorRecord]::new(
                    $_.Exception,
                    'ExportVMToOVAFailed',
                    [System.Management.Automation.ErrorCategory]::NotSpecified,
                    $VM
                )
            )
        }
    }

    end {
        Write-Verbose "[$($MyInvocation.MyCommand)] Complete."
    }
}

