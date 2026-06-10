function Invoke-UpdateCLVMItem {
<#
.SYNOPSIS
    Interactive orchestrator: updates an existing VM-based Content Library item.

.DESCRIPTION
    Collects vCenter object references interactively, then calls
    Update-ContentLibraryVMItem. Suitable for distribution to operators
    who do not work directly with the pipeline-oriented core functions.

    Requires an active Connect-ContentLibraryVIServer session.
    Requires: Update-ContentLibraryVMItem, Test-VMReadyForPublish

.PARAMETER ContentLibraryName
    Name of the Content Library containing the item to update.

.PARAMETER TemplateItemName
    Name of the existing Content Library item to update.

.PARAMETER SourceVMName
    Name of the source VM to publish from.

.PARAMETER ItemType
    Target item type: 'ovf' (default) or 'vm-template'.

.PARAMETER Notes
    Optional notes string or array to set on the item.

.PARAMETER Force
    Suppress VM readiness check warnings and proceed.

.EXAMPLE
    Invoke-UpdateCLVMItem `
        -ContentLibraryName 'VCF Templates' `
        -TemplateItemName   'RHEL9-Base' `
        -SourceVMName       'RHEL9-Golden' `
        -ItemType           'ovf' `
        -Notes              @('RHEL 9.4 — April 2026 patch cycle', 'Kernel: 5.14.0-427.el9.x86_64')

.NOTES
    NAME:       Invoke-UpdateCLVMItem
    AUTHOR:     Marc Mitsialis
    EMAIL:      marc.mitsialis@gmail.com
    LASTEDIT:   2026-04-13
    VERSION:    1.1.0
    REQUIRES:   VMware PowerCLI 12.0 or later
    CHANGELOG:
        1.1.0 (2026-04-13) - Added: calls Initialize-PowerCLIModules to auto-load required PowerCLI modules
        1.0.1 (2026-04-13) - BUGFIX: Renamed -Description parameter to -Notes for parity with Update-ContentLibraryVMItem
        1.0.0 (2026-04-13) - Initial release
#>
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [Parameter(Mandatory)]
        [string]$ContentLibraryName,

        [Parameter(Mandatory)]
        [string]$TemplateItemName,

        [Parameter(Mandatory)]
        [string]$SourceVMName,

        [Parameter()]
        [ValidateSet('ovf', 'vm-template')]
        [string]$ItemType = 'ovf',

        [Parameter()]
        [string[]]$Notes,

        [Parameter()]
        [switch]$Force
    )

    Initialize-PowerCLIModules

    # Resolve objects — fail early with clear messages
    Write-Verbose "[$($MyInvocation.MyCommand)] Resolving objects"

    $lib  = Get-ContentLibrary -Name $ContentLibraryName -ErrorAction Stop
    $item = Get-ContentLibraryItem -Name $TemplateItemName `
        -ContentLibrary $lib -ErrorAction Stop
    $vm   = Get-VM -Name $SourceVMName -ErrorAction Stop

    # Preview
    Write-Host "`n=== Update Preview ===" -ForegroundColor Cyan
    Write-Host "  Library     : $($lib.Name)"
    Write-Host "  Item        : $($item.Name)  (UID: $($item.Id))"
    Write-Host "  Current Ver : $($item.ContentVersion)  Type: $($item.ItemType)"
    Write-Host "  Source VM   : $($vm.Name)  [$($vm.PowerState)]"
    Write-Host "  Target Type : $ItemType"

    if (-not $PSCmdlet.ShouldProcess("'$TemplateItemName' in '$ContentLibraryName'", 'Update content')) { return }

    # Splat optional Notes only if provided
    $callParams = @{
        VM       = $vm
        ItemType = $ItemType
        Force    = $Force
    }
    if ($PSBoundParameters.ContainsKey('Notes')) { $callParams['Notes'] = $Notes }

    $item | Update-ContentLibraryVMItem @callParams
}

function Invoke-UpdateCLISOItem {
<#
.SYNOPSIS
    Interactive orchestrator: replaces an existing ISO Content Library item.

.DESCRIPTION
    Resolves the library item by name and calls Update-ContentLibraryISOItem.
    Suitable for distribution to operators who do not work directly with the
    pipeline-oriented core functions.

    Requires an active Connect-ContentLibraryVIServer session.
    Requires: Update-ContentLibraryISOItem

.PARAMETER ContentLibraryName
    Name of the Content Library containing the ISO item to update.

.PARAMETER ISOItemName
    Name of the existing ISO item in the library.

.PARAMETER ISOPath
    Full path to the replacement .iso file on the local filesystem.

.EXAMPLE
    Invoke-UpdateCLISOItem `
        -ContentLibraryName 'ISOs' `
        -ISOItemName        'RHEL9-Boot' `
        -ISOPath            'D:\ISOs\rhel-9.4-x86_64-boot.iso'

.NOTES
    NAME:       Invoke-UpdateCLISOItem
    AUTHOR:     Marc Mitsialis
    EMAIL:      marc.mitsialis@gmail.com
    LASTEDIT:   2026-04-13
    VERSION:    1.1.0
    REQUIRES:   VMware PowerCLI 12.0 or later, CIS endpoint access (vCenter 7.0+)
    CHANGELOG:
        1.1.0 (2026-04-13) - Added: calls Initialize-PowerCLIModules to auto-load required PowerCLI modules
        1.0.0 (2026-04-13) - Initial release
#>
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [Parameter(Mandatory)]
        [string]$ContentLibraryName,

        [Parameter(Mandatory)]
        [string]$ISOItemName,

        [Parameter(Mandatory)]
        [ValidateScript({
            if (-not (Test-Path -LiteralPath $_ -PathType Leaf)) { throw "File not found: '$_'" }
            if ([System.IO.Path]::GetExtension($_) -ine '.iso') { throw "Must be an .iso file: '$_'" }
            $true
        })]
        [string]$ISOPath
    )

    Initialize-PowerCLIModules

    $lib  = Get-ContentLibrary -Name $ContentLibraryName -ErrorAction Stop
    $item = Get-ContentLibraryItem -Name $ISOItemName -ContentLibrary $lib -ErrorAction Stop

    Write-Host "`n=== ISO Update Preview ===" -ForegroundColor Cyan
    Write-Host "  Library     : $($lib.Name)"
    Write-Host "  Item        : $($item.Name)  (UID: $($item.Id))"
    Write-Host "  Current Ver : $($item.ContentVersion)"
    Write-Host "  Source ISO  : $(Split-Path $ISOPath -Leaf)"

    if (-not $PSCmdlet.ShouldProcess("'$ISOItemName' in '$ContentLibraryName'", 'Replace ISO content')) { return }

    $item | Update-ContentLibraryISOItem -ISOPath $ISOPath
}

function Invoke-UpdateCLVMBatch {
<#
.SYNOPSIS
    Interactive orchestrator: batch-updates multiple VM-based Content Library items.

.DESCRIPTION
    Accepts a structured array defining VM-to-item mappings, resolves all objects
    upfront, then calls Update-ContentLibraryVMItem for each entry. Reports a
    per-item result summary on completion.

    Requires an active Connect-ContentLibraryVIServer session.
    Requires: Update-ContentLibraryVMItem, Test-VMReadyForPublish

.PARAMETER ContentLibraryName
    The Content Library containing all items to update.

.PARAMETER UpdateMap
    Array of hashtables, each with keys:
      ItemName    - Name of the existing Content Library item  [string, required]
      VMName      - Name of the source VM                      [string, required]
      ItemType    - 'ovf' or 'vm-template'                     [string, optional — defaults to 'ovf']
      Notes       - Notes string or string array               [string/string[], optional]

.PARAMETER Force
    Suppress VM readiness check warnings and proceed for all items.

.EXAMPLE
    $map = @(
        @{ ItemName = 'RHEL9-Base';    VMName = 'RHEL9-Golden';    ItemType = 'ovf' }
        @{ ItemName = 'RHEL10-Base';   VMName = 'RHEL10-Golden';   ItemType = 'ovf' }
        @{ ItemName = 'Win2022-Base';  VMName = 'Win2022-Golden';  ItemType = 'vm-template' }
    )
    Invoke-UpdateCLVMBatch -ContentLibraryName 'VCF Templates' -UpdateMap $map

.NOTES
    NAME:       Invoke-UpdateCLVMBatch
    AUTHOR:     Marc Mitsialis
    EMAIL:      marc.mitsialis@gmail.com
    LASTEDIT:   2026-04-13
    VERSION:    1.1.0
    REQUIRES:   VMware PowerCLI 12.0 or later
    CHANGELOG:
        1.1.0 (2026-04-13) - Added: calls Initialize-PowerCLIModules to auto-load required PowerCLI modules
        1.0.1 (2026-04-13) - BUGFIX: Renamed UpdateMap 'Description' key to 'Notes' for parity with Update-ContentLibraryVMItem
        1.0.0 (2026-04-13) - Initial release
#>
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [Parameter(Mandatory)]
        [string]$ContentLibraryName,

        [Parameter(Mandatory)]
        [hashtable[]]$UpdateMap,

        [Parameter()]
        [switch]$Force
    )

    Initialize-PowerCLIModules

    $lib = Get-ContentLibrary -Name $ContentLibraryName -ErrorAction Stop

    Write-Host "`n=== Batch Update Preview ===" -ForegroundColor Cyan
    Write-Host "  Library : $($lib.Name)"
    Write-Host "  Items   : $($UpdateMap.Count)`n"

    # Resolve all objects upfront — surface errors before any updates run
    $resolved = foreach ($entry in $UpdateMap) {
        $item = Get-ContentLibraryItem -Name $entry.ItemName -ContentLibrary $lib -ErrorAction Stop
        $vm   = Get-VM -Name $entry.VMName -ErrorAction Stop
        @{
            Item        = $item
            VM          = $vm
            ItemType    = if ($entry.ItemType) { $entry.ItemType } else { 'ovf' }
            Notes = $entry.Notes
        }
    }

    $resolved | ForEach-Object {
        Write-Host ("  {0,-25} <- {1,-25} as {2}" -f $_.Item.Name, $_.VM.Name, $_.ItemType)
    }

    if (-not $PSCmdlet.ShouldProcess("$($resolved.Count) items in '$ContentLibraryName'", 'Batch update')) { return }

    $results = foreach ($r in $resolved) {
        $callParams = @{ VM = $r.VM; ItemType = $r.ItemType; Force = $Force }
        if ($r.Notes) { $callParams['Notes'] = $r.Notes }

        $r.Item | Update-ContentLibraryVMItem @callParams
    }

    Write-Host "`n=== Batch Result ===" -ForegroundColor Cyan
    $results | Select-Object Name, ItemType, ContentVersion,
        @{ N = 'Size_GB'; E = { [math]::Round($_.Size / 1GB, 2) } },
        LastWriteTime | Format-Table -AutoSize
}

function Invoke-NewCLVMItem {
<#
.SYNOPSIS
    Interactive orchestrator: creates a new VM-based Content Library item.

.DESCRIPTION
    Resolves vCenter objects by name and calls New-ContentLibraryVMItem.
    Warns if an item with the same name already exists in the target library.

    Requires an active Connect-ContentLibraryVIServer session.
    Requires: New-ContentLibraryVMItem, Test-VMReadyForPublish

.PARAMETER ContentLibraryName
    Name of the target Content Library.

.PARAMETER NewItemName
    Name for the new Content Library item.

.PARAMETER SourceVMName
    Name of the source VM to publish from.

.PARAMETER ItemType
    Item type: 'ovf' (default) or 'vm-template'.

.PARAMETER Notes
    Optional notes string or array.

.PARAMETER Location
    Optional. The compute resource (Cluster, VMHost, or ResourcePool) for the
    vm-template inventory object. Required only when ItemType is 'vm-template' and
    a CIS session is not available for auto-resolution. Ignored for 'ovf' items.

.PARAMETER Force
    Suppress VM readiness check warnings and proceed.

.EXAMPLE
    Invoke-NewCLVMItem `
        -ContentLibraryName 'VCF Templates' `
        -NewItemName        'RHEL10-Base' `
        -SourceVMName       'RHEL10-Golden' `
        -ItemType           'ovf' `
        -Notes              @('RHEL 10.0 — initial template', 'Created: 2026-04-13')

.EXAMPLE
    # vm-template with explicit Location when CIS session is unavailable
    Invoke-NewCLVMItem `
        -ContentLibraryName 'VCF Templates' `
        -NewItemName        'RHEL10-Base' `
        -SourceVMName       'RHEL10-Golden' `
        -ItemType           'vm-template' `
        -Location           (Get-Cluster 'Production-Cluster')

.NOTES
    NAME:       Invoke-NewCLVMItem
    AUTHOR:     Marc Mitsialis
    EMAIL:      marc.mitsialis@gmail.com
    LASTEDIT:   2026-04-13
    VERSION:    1.2.0
    REQUIRES:   VMware PowerCLI 12.0 or later
    CHANGELOG:
        1.2.0 (2026-04-13) - Added optional -Location parameter for vm-template; forwarded to New-ContentLibraryVMItem when provided
        1.1.0 (2026-04-13) - Added: calls Initialize-PowerCLIModules to auto-load required PowerCLI modules
        1.0.1 (2026-04-13) - BUGFIX: Renamed -Description parameter to -Notes for parity with New-ContentLibraryVMItem
        1.0.0 (2026-04-13) - Initial release
#>
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [Parameter(Mandatory)]
        [string]$ContentLibraryName,

        [Parameter(Mandatory)]
        [string]$NewItemName,

        [Parameter(Mandatory)]
        [string]$SourceVMName,

        [Parameter()]
        [ValidateSet('ovf', 'vm-template')]
        [string]$ItemType = 'ovf',

        [Parameter()]
        [string[]]$Notes,

        [Parameter()]
        [object]$Location,

        [Parameter()]
        [switch]$Force
    )

    Initialize-PowerCLIModules

    $lib = Get-ContentLibrary -Name $ContentLibraryName -ErrorAction Stop
    $vm  = Get-VM -Name $SourceVMName -ErrorAction Stop

    # Warn on duplicate name before proceeding
    $existing = Get-ContentLibraryItem -Name $NewItemName -ContentLibrary $lib -ErrorAction SilentlyContinue
    if ($existing) {
        Write-Warning "An item named '$NewItemName' already exists in '$ContentLibraryName' (UID: $($existing.Id))."
        Write-Warning "Proceeding will create a DUPLICATE with a new UID. Use Update-ContentLibraryVMItem to update the existing item."
    }

    Write-Host "`n=== New Item Preview ===" -ForegroundColor Cyan
    Write-Host "  Library   : $($lib.Name)"
    Write-Host "  New Item  : $NewItemName"
    Write-Host "  Source VM : $($vm.Name)  [$($vm.PowerState)]"
    Write-Host "  Item Type : $ItemType"

    if (-not $PSCmdlet.ShouldProcess("'$NewItemName' in '$ContentLibraryName'", 'Create new item')) { return }

    $callParams = @{ Name = $NewItemName; ItemType = $ItemType; Force = $Force }
    if ($PSBoundParameters.ContainsKey('Notes'))     { $callParams['Notes']     = $Notes }
    if ($PSBoundParameters.ContainsKey('Location'))  { $callParams['Location']  = $Location }

    $newItem = $lib | New-ContentLibraryVMItem -VM $vm @callParams

    Write-Host "`nNew item created:" -ForegroundColor Green
    Write-Host "  Name : $($newItem.Name)"
    Write-Host "  UID  : $($newItem.Id)"
    Write-Host "  Type : $($newItem.ItemType)"
    Write-Host "  Ver  : $($newItem.ContentVersion)"

    Write-Output $newItem
}

function Invoke-NewCLISOItem {
<#
.SYNOPSIS
    Interactive orchestrator: creates a new ISO Content Library item from a local file.

.DESCRIPTION
    Resolves the target library by name and calls New-ContentLibraryISOItem.
    Validates the ISO file exists before any API calls are made.

    Requires an active Connect-ContentLibraryVIServer session.
    Requires: New-ContentLibraryISOItem

.PARAMETER ContentLibraryName
    Name of the target Content Library.

.PARAMETER NewItemName
    Name for the new ISO item in the library.

.PARAMETER ISOPath
    Full path to the .iso file on the local filesystem.

.PARAMETER Description
    Optional description string or array.

.EXAMPLE
    Invoke-NewCLISOItem `
        -ContentLibraryName 'ISOs' `
        -NewItemName        'RHEL10-Boot' `
        -ISOPath            'D:\ISOs\rhel-10.0-x86_64-boot.iso' `
        -Description        'RHEL 10.0 boot media — April 2026'

.NOTES
    NAME:       Invoke-NewCLISOItem
    AUTHOR:     Marc Mitsialis
    EMAIL:      marc.mitsialis@gmail.com
    LASTEDIT:   2026-04-13
    VERSION:    1.1.0
    REQUIRES:   VMware PowerCLI 12.0 or later, CIS endpoint access (vCenter 7.0+)
    CHANGELOG:
        1.1.0 (2026-04-13) - Added: calls Initialize-PowerCLIModules to auto-load required PowerCLI modules
        1.0.0 (2026-04-13) - Initial release
#>
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [Parameter(Mandatory)]
        [string]$ContentLibraryName,

        [Parameter(Mandatory)]
        [string]$NewItemName,

        [Parameter(Mandatory)]
        [ValidateScript({
            if (-not (Test-Path -LiteralPath $_ -PathType Leaf)) { throw "File not found: '$_'" }
            if ([System.IO.Path]::GetExtension($_) -ine '.iso') { throw "Must be an .iso file: '$_'" }
            $true
        })]
        [string]$ISOPath,

        [Parameter()]
        [string[]]$Description
    )

    Initialize-PowerCLIModules

    $lib     = Get-ContentLibrary -Name $ContentLibraryName -ErrorAction Stop
    $isoFile = Get-Item -LiteralPath $ISOPath
    $sizeMB  = [math]::Round($isoFile.Length / 1MB, 1)

    Write-Host "`n=== New ISO Item Preview ===" -ForegroundColor Cyan
    Write-Host "  Library   : $($lib.Name)"
    Write-Host "  New Item  : $NewItemName"
    Write-Host "  ISO File  : $($isoFile.Name)  ($sizeMB MB)"

    if (-not $PSCmdlet.ShouldProcess("'$NewItemName' in '$ContentLibraryName'", 'Upload new ISO item')) { return }

    $callParams = @{ Name = $NewItemName; ISOPath = $ISOPath }
    if ($PSBoundParameters.ContainsKey('Description')) { $callParams['Description'] = $Description }

    $newItem = $lib | New-ContentLibraryISOItem @callParams

    Write-Host "`nISO item created:" -ForegroundColor Green
    Write-Host "  Name : $($newItem.Name)"
    Write-Host "  UID  : $($newItem.Id)"
    Write-Host "  Ver  : $($newItem.ContentVersion)"

    Write-Output $newItem
}

function Invoke-ConvertCLItemType {
<#
.SYNOPSIS
    Interactive orchestrator: changes the ItemType of a Content Library item by
    deleting the existing item and recreating it with the new type.

.DESCRIPTION
    This operation CHANGES the item UID. All downstream automation, subscribed
    library references, and documentation that reference the old UID must be
    updated after conversion.

    Steps performed:
      1. Retrieve and display the existing item and old UID
      2. Require operator to type 'CONVERT' to proceed
      3. Remove the existing item
      4. Call New-ContentLibraryVMItem with the new ItemType
      5. Display old and new UID side by side

    Requires an active Connect-ContentLibraryVIServer session.
    Requires: New-ContentLibraryVMItem, Test-VMReadyForPublish

.PARAMETER ContentLibraryName
    Name of the Content Library containing the item.

.PARAMETER TemplateItemName
    Name of the existing item to convert.

.PARAMETER SourceVMName
    Name of the source VM used to recreate the item.

.PARAMETER NewItemType
    The target ItemType: 'ovf' or 'vm-template'.

.PARAMETER Notes
    Optional notes string or array for the new item.

.PARAMETER Location
    Optional. The compute resource (Cluster, VMHost, or ResourcePool) for the
    vm-template inventory object. Required only when NewItemType is 'vm-template' and
    a CIS session is not available for auto-resolution. Ignored for 'ovf' items.

.PARAMETER Force
    Suppress VM readiness check warnings when recreating the item.

.EXAMPLE
    Invoke-ConvertCLItemType `
        -ContentLibraryName 'VCF Templates' `
        -TemplateItemName   'Win2022-Base' `
        -SourceVMName       'Win2022-Golden' `
        -NewItemType        'ovf' `
        -Notes              @('Converted from vm-template to OVF — 2026-04-13', 'CAB approval: CAB-2026-042')

.NOTES
    NAME:       Invoke-ConvertCLItemType
    AUTHOR:     Marc Mitsialis
    EMAIL:      marc.mitsialis@gmail.com
    LASTEDIT:   2026-04-13
    VERSION:    1.2.0
    REQUIRES:   VMware PowerCLI 12.0 or later
    CHANGELOG:
        1.2.0 (2026-04-13) - Added optional -Location parameter for vm-template; forwarded to New-ContentLibraryVMItem when provided
        1.1.0 (2026-04-13) - Added: calls Initialize-PowerCLIModules to auto-load required PowerCLI modules
        1.0.1 (2026-04-13) - BUGFIX: Renamed -Description parameter to -Notes for parity with New-ContentLibraryVMItem
        1.0.0 (2026-04-13) - Initial release
#>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'High')]
    param(
        [Parameter(Mandatory)]
        [string]$ContentLibraryName,

        [Parameter(Mandatory)]
        [string]$TemplateItemName,

        [Parameter(Mandatory)]
        [string]$SourceVMName,

        [Parameter(Mandatory)]
        [ValidateSet('ovf', 'vm-template')]
        [string]$NewItemType,

        [Parameter()]
        [string[]]$Notes,

        [Parameter()]
        [object]$Location,

        [Parameter()]
        [switch]$Force
    )

    Initialize-PowerCLIModules

    $lib      = Get-ContentLibrary -Name $ContentLibraryName -ErrorAction Stop
    $existing = Get-ContentLibraryItem -Name $TemplateItemName -ContentLibrary $lib -ErrorAction Stop
    $vm       = Get-VM -Name $SourceVMName -ErrorAction Stop

    Write-Host "`n=== ItemType Conversion ===" -ForegroundColor Yellow
    Write-Host "  Library      : $($lib.Name)"
    Write-Host "  Item         : $($existing.Name)"
    Write-Host "  Current Type : $($existing.ItemType)"
    Write-Host "  New Type     : $NewItemType"
    Write-Host "  Old UID      : $($existing.Id)" -ForegroundColor Red
    Write-Host "  Source VM    : $($vm.Name)  [$($vm.PowerState)]"
    Write-Host "`n  WARNING: The item UID will change. Update all references to the old UID." -ForegroundColor Yellow

    if ($existing.ItemType -eq $NewItemType) {
        Write-Host "`nItem is already type '$NewItemType'. No conversion needed." -ForegroundColor Green
        return $existing
    }

    # Require explicit typed confirmation — ShouldProcess alone is not sufficient for this operation
    $confirm = Read-Host "`nType 'CONVERT' to proceed, or anything else to cancel"
    if ($confirm -ne 'CONVERT') {
        Write-Host "Conversion cancelled." -ForegroundColor Yellow
        return
    }

    if (-not $PSCmdlet.ShouldProcess("'$TemplateItemName' in '$ContentLibraryName'", 'Delete and recreate with new ItemType')) { return }

    $oldUID = $existing.Id

    Write-Host "`nDeleting existing item..." -ForegroundColor Yellow
    Remove-ContentLibraryItem -ContentLibraryItem $existing -Confirm:$false -ErrorAction Stop

    Write-Host "Creating new item as '$NewItemType'..." -ForegroundColor Cyan

    $callParams = @{ Name = $TemplateItemName; ItemType = $NewItemType; Force = $Force }
    if ($PSBoundParameters.ContainsKey('Notes'))    { $callParams['Notes']    = $Notes }
    if ($PSBoundParameters.ContainsKey('Location')) { $callParams['Location'] = $Location }

    $newItem = $lib | New-ContentLibraryVMItem -VM $vm @callParams

    Write-Host "`n=== Conversion Complete ===" -ForegroundColor Green
    Write-Host "  Item     : $($newItem.Name)"
    Write-Host "  New Type : $($newItem.ItemType)" -ForegroundColor Green
    Write-Host "  Old UID  : $oldUID" -ForegroundColor Red
    Write-Host "  New UID  : $($newItem.Id)" -ForegroundColor Green
    Write-Host "`n  ACTION REQUIRED: Update all automation and documentation referencing the old UID." -ForegroundColor Yellow

    Write-Output $newItem
}

function Invoke-ImportOVAToVM {
<#
.SYNOPSIS
    Interactive orchestrator: deploys an OVA or OVF package as a new virtual machine.

.DESCRIPTION
    Resolves vCenter objects by name and calls Import-OVAToVM. Displays a
    deployment preview and requires ShouldProcess confirmation before invoking
    the import.

    Requires an active Connect-VIServer session.
    Requires: Import-OVAToVM

.PARAMETER OVAPath
    Full path to the local .ova or .ovf file to deploy.

.PARAMETER VMHostName
    Name of the target VMHost. Resolved with Get-VMHost.

.PARAMETER DatastoreName
    Name of the target datastore. Resolved with Get-Datastore.

.PARAMETER VMName
    Optional name override for the deployed VM. If omitted, the OVF descriptor
    name is used.

.PARAMETER FolderName
    Optional name of the VM folder for inventory placement.
    Resolved with Get-Folder -Type VM.

.PARAMETER DiskStorageFormat
    Disk format for deployed virtual disks. Defaults to Thin.

.EXAMPLE
    Invoke-ImportOVAToVM `
        -OVAPath       'D:\OVAs\RHEL10.ova' `
        -VMHostName    'esx01.lab.local' `
        -DatastoreName 'vsanDatastore'

.EXAMPLE
    Invoke-ImportOVAToVM `
        -OVAPath           'D:\OVAs\RHEL10.ova' `
        -VMHostName        'esx01.lab.local' `
        -DatastoreName     'vsanDatastore' `
        -VMName            'RHEL10-Golden' `
        -FolderName        'Golden Images' `
        -DiskStorageFormat Thin

.NOTES
    NAME:       Invoke-ImportOVAToVM
    AUTHOR:     Marc Mitsialis
    EMAIL:      marc.mitsialis@gmail.com
    LASTEDIT:   2026-04-14
    VERSION:    1.0.0
    REQUIRES:   VMware PowerCLI 12.0 or later
    CHANGELOG:
        1.0.0 (2026-04-14) - Initial release
#>
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [Parameter(Mandatory)]
        [ValidateScript({
            if (-not (Test-Path -LiteralPath $_ -PathType Leaf)) { throw "File not found: '$_'" }
            $ext = [System.IO.Path]::GetExtension($_)
            if ($ext -ine '.ova' -and $ext -ine '.ovf') { throw "File must have .ova or .ovf extension: '$_'" }
            $true
        })]
        [string]$OVAPath,

        [Parameter(Mandatory)]
        [string]$VMHostName,

        [Parameter(Mandatory)]
        [string]$DatastoreName,

        [Parameter()]
        [string]$VMName,

        [Parameter()]
        [string]$FolderName,

        [Parameter()]
        [ValidateSet('Thin', 'Thick', 'EagerZeroedThick')]
        [string]$DiskStorageFormat = 'Thin'
    )

    Initialize-PowerCLIModules

    $ovaFile   = Get-Item -LiteralPath $OVAPath
    $vmHost    = Get-VMHost   -Name $VMHostName    -ErrorAction Stop
    $datastore = Get-Datastore -Name $DatastoreName -ErrorAction Stop

    $resolvedFolder = $null
    if ($PSBoundParameters.ContainsKey('FolderName')) {
        $resolvedFolder = Get-Folder -Name $FolderName -Type VM -ErrorAction Stop
    }

    $displayName = if ($PSBoundParameters.ContainsKey('VMName')) { $VMName } else { '(from OVF descriptor)' }

    Write-Host "`n=== OVA Deploy Preview ===" -ForegroundColor Cyan
    Write-Host "  Source     : $($ovaFile.Name)  ($([math]::Round($ovaFile.Length / 1MB, 0)) MB)"
    Write-Host "  Target Host: $($vmHost.Name)"
    Write-Host "  Datastore  : $($datastore.Name)"
    Write-Host "  VM Name    : $displayName"
    Write-Host "  Disk Format: $DiskStorageFormat"
    if ($resolvedFolder) { Write-Host "  Folder     : $($resolvedFolder.Name)" }

    if (-not $PSCmdlet.ShouldProcess("VMHost '$VMHostName'", "Deploy OVA '$($ovaFile.Name)'")) { return }

    $callParams = @{
        OVAPath           = $OVAPath
        Datastore         = $datastore
        DiskStorageFormat = $DiskStorageFormat
    }
    if ($PSBoundParameters.ContainsKey('VMName')) { $callParams['Name']              = $VMName }
    if ($null -ne $resolvedFolder)                { $callParams['InventoryLocation'] = $resolvedFolder }

    $newVM = $vmHost | Import-OVAToVM @callParams

    if ($newVM) {
        Write-Host "`nVM deployed:" -ForegroundColor Green
        Write-Host "  Name       : $($newVM.Name)"
        Write-Host "  Power State: $($newVM.PowerState)"
        Write-Host "  Host       : $($newVM.VMHost)"
        Write-Output $newVM
    }
}

function Invoke-ImportOVAToCLItem {
<#
.SYNOPSIS
    Interactive orchestrator: imports an OVA or OVF package as a new Content Library item.

.DESCRIPTION
    Resolves vCenter objects by name and calls Import-OVAToContentLibrary.
    Displays an import preview and requires ShouldProcess confirmation.

    For ItemType 'ovf': uploads files directly via CIS API — no staging VM needed.
    For ItemType 'vm-template': deploys a staging VM first; -StagingVMHostName
    and -StagingDatastoreName are required in that case.

    Requires an active Connect-ContentLibraryVIServer session.
    Requires: Import-OVAToContentLibrary, Import-OVAToVM, New-ContentLibraryVMItem

.PARAMETER ContentLibraryName
    Name of the target Content Library.

.PARAMETER OVAPath
    Full path to the local .ova or .ovf file to import.

.PARAMETER NewItemName
    Name for the new Content Library item.

.PARAMETER ItemType
    The Content Library item type: 'ovf' (default) or 'vm-template'.

.PARAMETER Notes
    Optional notes string or array.

.PARAMETER Location
    Optional. Compute resource for vm-template inventory registration.
    Ignored for 'ovf' items.

.PARAMETER StagingVMHostName
    Required when ItemType is 'vm-template'. Name of the host for the staging VM.

.PARAMETER StagingDatastoreName
    Required when ItemType is 'vm-template'. Name of the staging datastore.

.PARAMETER StagingVMName
    Optional name for the staging VM when ItemType is 'vm-template'.

.PARAMETER RemoveStagingVM
    When ItemType is 'vm-template': if specified, removes the staging vSphere
    template from inventory after the Content Library item is created.

.PARAMETER DiskStorageFormat
    Disk format for the staging VM when ItemType is 'vm-template'. Defaults to Thin.

.EXAMPLE
    # Direct OVF import (no staging VM)
    Invoke-ImportOVAToCLItem `
        -ContentLibraryName 'VCF Templates' `
        -OVAPath            'D:\OVAs\RHEL10.ova' `
        -NewItemName        'RHEL10-Base' `
        -ItemType           'ovf' `
        -Notes              @('RHEL 10.0 — April 2026', 'Source: vendor OVA')

.EXAMPLE
    # Import as vm-template with staging VM cleanup
    Invoke-ImportOVAToCLItem `
        -ContentLibraryName   'VCF Templates' `
        -OVAPath              'D:\OVAs\RHEL10.ova' `
        -NewItemName          'RHEL10-Base' `
        -ItemType             'vm-template' `
        -StagingVMHostName    'esx01.lab.local' `
        -StagingDatastoreName 'vsanDatastore' `
        -RemoveStagingVM

.NOTES
    NAME:       Invoke-ImportOVAToCLItem
    AUTHOR:     Marc Mitsialis
    EMAIL:      marc.mitsialis@gmail.com
    LASTEDIT:   2026-04-14
    VERSION:    1.0.0
    REQUIRES:   VMware PowerCLI 12.0 or later, CIS endpoint access (vCenter 7.0+)
    CHANGELOG:
        1.0.0 (2026-04-14) - Initial release
#>
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [Parameter(Mandatory)]
        [string]$ContentLibraryName,

        [Parameter(Mandatory)]
        [ValidateScript({
            if (-not (Test-Path -LiteralPath $_ -PathType Leaf)) { throw "File not found: '$_'" }
            $ext = [System.IO.Path]::GetExtension($_)
            if ($ext -ine '.ova' -and $ext -ine '.ovf') { throw "File must have .ova or .ovf extension: '$_'" }
            $true
        })]
        [string]$OVAPath,

        [Parameter(Mandatory)]
        [string]$NewItemName,

        [Parameter()]
        [ValidateSet('ovf', 'vm-template')]
        [string]$ItemType = 'ovf',

        [Parameter()]
        [string[]]$Notes,

        [Parameter()]
        [object]$Location,

        [Parameter()]
        [string]$StagingVMHostName,

        [Parameter()]
        [string]$StagingDatastoreName,

        [Parameter()]
        [string]$StagingVMName,

        [Parameter()]
        [switch]$RemoveStagingVM,

        [Parameter()]
        [ValidateSet('Thin', 'Thick', 'EagerZeroedThick')]
        [string]$DiskStorageFormat = 'Thin'
    )

    Initialize-PowerCLIModules

    # Validate vm-template staging parameter names before any API calls
    if ($ItemType -eq 'vm-template') {
        if (-not $PSBoundParameters.ContainsKey('StagingVMHostName')) {
            throw "-StagingVMHostName is required when ItemType is 'vm-template'."
        }
        if (-not $PSBoundParameters.ContainsKey('StagingDatastoreName')) {
            throw "-StagingDatastoreName is required when ItemType is 'vm-template'."
        }
    }

    $ovaFile = Get-Item -LiteralPath $OVAPath
    $lib     = Get-ContentLibrary -Name $ContentLibraryName -ErrorAction Stop

    $stagingHost      = $null
    $stagingDatastore = $null
    if ($ItemType -eq 'vm-template') {
        $stagingHost      = Get-VMHost    -Name $StagingVMHostName    -ErrorAction Stop
        $stagingDatastore = Get-Datastore -Name $StagingDatastoreName -ErrorAction Stop
    }

    Write-Host "`n=== OVA Import to Content Library ===" -ForegroundColor Cyan
    Write-Host "  Library   : $($lib.Name)"
    Write-Host "  New Item  : $NewItemName"
    Write-Host "  Item Type : $ItemType"
    Write-Host "  Source    : $($ovaFile.Name)  ($([math]::Round($ovaFile.Length / 1MB, 0)) MB)"
    if ($ItemType -eq 'vm-template') {
        Write-Host "  Staging Host     : $($stagingHost.Name)"
        Write-Host "  Staging Datastore: $($stagingDatastore.Name)"
        Write-Host "  Disk Format      : $DiskStorageFormat"
        Write-Host "  Remove Staging VM: $($RemoveStagingVM.IsPresent)"
    }

    if (-not $PSCmdlet.ShouldProcess(
            "'$NewItemName' in '$ContentLibraryName'",
            "Import OVA as '$ItemType' item")) { return }

    $callParams = @{
        OVAPath           = $OVAPath
        Name              = $NewItemName
        ItemType          = $ItemType
        DiskStorageFormat = $DiskStorageFormat
    }
    if ($PSBoundParameters.ContainsKey('Notes'))         { $callParams['Notes']         = $Notes }
    if ($PSBoundParameters.ContainsKey('Location'))      { $callParams['Location']      = $Location }
    if ($PSBoundParameters.ContainsKey('StagingVMName')) { $callParams['StagingVMName'] = $StagingVMName }
    if ($RemoveStagingVM)                                { $callParams['RemoveStagingVM'] = $true }
    if ($null -ne $stagingHost)                          { $callParams['StagingVMHost']      = $stagingHost }
    if ($null -ne $stagingDatastore)                     { $callParams['StagingDatastore']   = $stagingDatastore }

    $newItem = $lib | Import-OVAToContentLibrary @callParams

    if ($newItem) {
        Write-Host "`nItem created:" -ForegroundColor Green
        Write-Host "  Name : $($newItem.Name)"
        Write-Host "  UID  : $($newItem.Id)"
        Write-Host "  Type : $($newItem.ItemType)"
        Write-Host "  Ver  : $($newItem.ContentVersion)"
        Write-Output $newItem
    }
}

function Invoke-ExportCLItemToOVA {
<#
.SYNOPSIS
    Interactive orchestrator: exports a Content Library item to a local OVA file.

.DESCRIPTION
    Resolves Content Library and vCenter objects by name, displays a preview, and
    calls Export-ContentLibraryItemToOVA.

    Suitable for distribution to operators who do not work directly with the
    pipeline-oriented core functions.

    Requires an active Connect-ContentLibraryVIServer session.
    Requires: Export-ContentLibraryItemToOVA

.PARAMETER ContentLibraryName
    Name of the Content Library containing the item to export.

.PARAMETER ItemName
    Name of the Content Library item to export.

.PARAMETER ExportPath
    Full path for the output .ova file, including filename and .ova extension.
    If a directory path is provided (no extension), the OVA is named '<ItemName>.ova'
    within that directory.

.PARAMETER StagingVMHostName
    Name of the VMHost for staging VM deployment. Resolved with Get-VMHost.

.PARAMETER StagingDatastoreName
    Name of the datastore for staging VM disk placement. Resolved with Get-Datastore.

.PARAMETER StagingVMName
    Optional name override for the staging VM.

.PARAMETER DiskStorageFormat
    Disk format for the staging VM. Defaults to Thin.

.PARAMETER KeepStagingVM
    Retains the staging VM in vCenter inventory after export.

.EXAMPLE
    Invoke-ExportCLItemToOVA `
        -ContentLibraryName   'VCF Templates' `
        -ItemName             'RHEL9-Base' `
        -ExportPath           'D:\Exports\RHEL9-Base.ova' `
        -StagingVMHostName    'esx01.lab.local' `
        -StagingDatastoreName 'vsanDatastore'

.NOTES
    NAME:       Invoke-ExportCLItemToOVA
    AUTHOR:     Marc Mitsialis
    EMAIL:      marc.mitsialis@gmail.com
    LASTEDIT:   2026-05-20
    VERSION:    1.0.0
    REQUIRES:   VMware PowerCLI 12.0 or later
    CHANGELOG:
        1.0.0 (2026-05-20) - Initial release
#>
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [Parameter(Mandatory)]
        [string]$ContentLibraryName,

        [Parameter(Mandatory)]
        [string]$ItemName,

        [Parameter(Mandatory)]
        [string]$ExportPath,

        [Parameter(Mandatory)]
        [string]$StagingVMHostName,

        [Parameter(Mandatory)]
        [string]$StagingDatastoreName,

        [Parameter()]
        [string]$StagingVMName,

        [Parameter()]
        [ValidateSet('Thin', 'Thick', 'EagerZeroedThick')]
        [string]$DiskStorageFormat = 'Thin',

        [Parameter()]
        [switch]$KeepStagingVM
    )

    $lib       = Get-ContentLibrary -Name $ContentLibraryName -ErrorAction Stop
    $item      = Get-ContentLibraryItem -Name $ItemName -ContentLibrary $lib -ErrorAction Stop
    $vmHost    = Get-VMHost -Name $StagingVMHostName -ErrorAction Stop
    $datastore = Get-Datastore -Name $StagingDatastoreName -ErrorAction Stop

    # Mirror the core function's path resolution for the preview display
    $displayPath = if ([System.IO.Path]::GetExtension($ExportPath) -eq '') {
        [System.IO.Path]::Combine($ExportPath, "$ItemName.ova")
    } else {
        $ExportPath
    }

    Write-Host "`n=== OVA Export Preview ===" -ForegroundColor Cyan
    Write-Host "  Library      : $($lib.Name)"
    Write-Host "  Item         : $($item.Name)  (UID: $($item.Id))"
    Write-Host "  Item Type    : $($item.ItemType)  v$($item.ContentVersion)"
    Write-Host "  Size         : $([math]::Round($item.Size / 1GB, 2)) GB  (export may differ after OVF packaging)"
    Write-Host "  Export To    : $displayPath"
    Write-Host "  Staging Host : $($vmHost.Name)"
    Write-Host "  Staging DS   : $($datastore.Name)"
    Write-Host "  Disk Format  : $DiskStorageFormat"
    Write-Host "  Keep Staging : $($KeepStagingVM.IsPresent)"

    if (-not $PSCmdlet.ShouldProcess("'$ItemName' in '$ContentLibraryName'", 'Export to OVA')) { return }

    $exportParams = @{
        ExportPath        = $ExportPath
        StagingVMHost     = $vmHost
        StagingDatastore  = $datastore
        DiskStorageFormat = $DiskStorageFormat
        KeepStagingVM     = $KeepStagingVM
    }
    if ($PSBoundParameters.ContainsKey('StagingVMName')) { $exportParams['StagingVMName'] = $StagingVMName }

    $result = $item | Export-ContentLibraryItemToOVA @exportParams

    if ($result) {
        Write-Host "`nExport complete:" -ForegroundColor Green
        Write-Host "  File     : $($result.ExportPath)"
        Write-Host "  Size     : $($result.Size_MB) MB"
        Write-Host "  Duration : $([math]::Round($result.Duration_s / 60, 1)) min"
        Write-Host "  Staging  : $(if ($result.StagingVMRemoved) { 'Removed' } else { 'Retained' })"
        Write-Output $result
    }
}

function Invoke-ExportVMToOVA {
<#
.SYNOPSIS
    Interactive orchestrator: exports a named VM from vCenter inventory to a local OVA file.

.DESCRIPTION
    Resolves the VM by name, displays a preview, and calls Export-VMToOVA.

    Suitable for distribution to operators who do not work directly with the
    pipeline-oriented core functions.

    Requires an active Connect-ContentLibraryVIServer session.
    Requires: Export-VMToOVA

.PARAMETER VMName
    Name of the VM to export. Resolved with Get-VM.

.PARAMETER ExportPath
    Full path for the output .ova file, including filename and .ova extension.
    If a directory path is provided (no extension), the OVA is named
    '<VMName>.ova' within that directory.

.PARAMETER PowerOffIfRequired
    Powers off the VM before export if it is running.

.PARAMETER RestoreOriginalPowerState
    Powers the VM back on after export if this function shut it down.

.EXAMPLE
    Invoke-ExportVMToOVA `
        -VMName     'RHEL9-Golden' `
        -ExportPath 'D:\Exports\RHEL9-Golden.ova'

.EXAMPLE
    Invoke-ExportVMToOVA `
        -VMName                  'RHEL9-Golden' `
        -ExportPath              'D:\Exports\' `
        -PowerOffIfRequired `
        -RestoreOriginalPowerState

.NOTES
    NAME:       Invoke-ExportVMToOVA
    AUTHOR:     Marc Mitsialis
    EMAIL:      marc.mitsialis@gmail.com
    LASTEDIT:   2026-05-28
    VERSION:    1.0.0
    REQUIRES:   VMware PowerCLI 12.0 or later
    CHANGELOG:
        1.0.0 (2026-05-28) - Initial release
#>
    [CmdletBinding(SupportsShouldProcess)]
    param(
        # Name of the VM to export — resolved with Get-VM
        [Parameter(Mandatory)]
        [string]$VMName,

        # Full .ova file path, or a directory path (file auto-named '<VMName>.ova')
        [Parameter(Mandatory)]
        [string]$ExportPath,

        # Power off a running VM before export rather than terminating with an error
        [Parameter()]
        [switch]$PowerOffIfRequired,

        # Start the VM after a successful export if this function shut it down
        [Parameter()]
        [switch]$RestoreOriginalPowerState
    )

    $vm = Get-VM -Name $VMName -ErrorAction Stop

    # Mirror the core function's path resolution for the preview display
    $displayPath = if ([System.IO.Path]::GetExtension($ExportPath) -eq '') {
        [System.IO.Path]::Combine($ExportPath, "$VMName.ova")
    } else {
        $ExportPath
    }

    Write-Host "`n=== OVA Export Preview ===" -ForegroundColor Cyan
    Write-Host "  VM           : $($vm.Name)"
    Write-Host "  Power State  : $($vm.PowerState)"
    Write-Host "  Guest OS     : $($vm.Guest.OSFullName)"
    Write-Host "  vCPU / RAM   : $($vm.NumCpu) vCPU / $($vm.MemoryGB) GB"
    Write-Host "  Disk (prov.) : $([math]::Round($vm.ProvisionedSpaceGB, 1)) GB"
    Write-Host "  Export To    : $displayPath"
    Write-Host "  Power Off    : $($PowerOffIfRequired.IsPresent)"
    Write-Host "  Restore Pwr  : $($RestoreOriginalPowerState.IsPresent)"

    if (-not $PSCmdlet.ShouldProcess("VM '$VMName'", 'Export to OVA')) { return }

    $exportParams = @{
        ExportPath               = $ExportPath
        PowerOffIfRequired       = $PowerOffIfRequired
        RestoreOriginalPowerState = $RestoreOriginalPowerState
    }

    $result = $vm | Export-VMToOVA @exportParams

    if ($result) {
        Write-Host "`nExport complete:" -ForegroundColor Green
        Write-Host "  File     : $($result.ExportPath)"
        Write-Host "  Size     : $($result.Size_MB) MB"
        Write-Host "  Duration : $([math]::Round($result.Duration_s / 60, 1)) min"
        Write-Host "  Power    : $(if ($result.PowerStateRestored) { 'Restored' } else { 'Unchanged' })"
        Write-Output $result
    }
}
