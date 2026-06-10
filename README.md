# xVMTemplateOps

VMware PowerCLI tools for Technical Deployment Managers: VM inspection, quality control during deployments, golden image maintenance, VM template lifecycle management, and Content Library release cycle orchestration.

## Installation

### From PowerShell Gallery

```powershell
Install-Module xVMTemplateOps
```

### Manual/Local Installation

```powershell
# Copy the module to a directory in your PSModulePath
Copy-Item -Path ".\xVMTemplateOps" -Destination "$PROFILE\..\Modules\" -Recurse

# Or add the module directory to PSModulePath
$env:PSModulePath += ";C:\Path\To\xVMTemplateOps"

# Import the module
Import-Module xVMTemplateOps
```

## Prerequisites

- PowerShell 7.0 or later
- VMware.VimAutomation.Core (12.0 or later)
- VMware.VimAutomation.Cis.Core (12.0 or later)

Install VMware PowerCLI with:
```powershell
Install-Module VMware.PowerCLI -SkipPublisherCheck -AllowClobber
```

## Quick Start

### Connect to vCenter

```powershell
$cred = Get-Credential
Connect-vCenters -vCenterList @("vcenter1.domain.com", "vcenter2.domain.com") -MyAdminCredential $cred
```

### Retrieve VM Details

```powershell
Get-VM | Get-vmDetails | Export-Csv -Path "vm_inventory.csv" -NoTypeInformation
```

### Manage Content Library VM Items

```powershell
# Create a new Content Library VM item
Invoke-NewCLVMItem -SourceVM "GoldenImage-Windows2022" -CLName "Golden-Images" -ItemName "Win2022-Gold-v1.5.0"

# Update an existing item
Invoke-UpdateCLVMItem -ItemName "Win2022-Gold-v1.4.0" -NewSourceVM "GoldenImage-Windows2022"
```

### Export and Import OVA Templates

```powershell
# Export a VM as OVA
Export-VMToOVA -VMName "GoldenImage-Ubuntu22" -DatastorePath "[datastore1] exports/" -Filename "ubuntu22-template.ova"

# Import OVA to Content Library as VM template
Import-OVAToContentLibrary -OVAPath "\\fileserver\templates\ubuntu22-template.ova" -CLName "Golden-Images" -ItemName "Ubuntu22-Template-v2.0"
```

## Function Categories

### Connection & Initialization
- `Connect-vCenters` — Establish connections to multiple vCenter servers
- `Disconnect-vCenters` — Disconnect from all connected vCenters
- `Connect-ContentLibraryVIServer` — Connect to vCenter with Content Library support
- `Initialize-PowerCLIModules` — Ensure PowerCLI modules are loaded

### VM Inventory & Inspection
- `Get-vmDetails` — Retrieve comprehensive VM configuration details
- `Get-vmwSCSIControllers` — Get SCSI controller information per VM
- `Get-vmDisksInfo` — Get disk configuration information
- `Get-vmDisksDetailed` — Get detailed disk information with datastore stats
- `Get-VmNicsInfo` — Get network adapter configuration
- `Export-VmDetails` — Export VM details to Excel file
- `Get-UnallocatedStorageLUNS` — Find unallocated storage LUNs

### Content Library Management
- `Get-ContentLibraryItemDetail` — Get detailed Content Library item information
- `Test-VMReadyForPublish` — Validate VM before publishing to Content Library
- `Update-ContentLibraryVMItem` — Update existing Content Library VM item from source
- `New-ContentLibraryVMItem` — Create new Content Library VM item
- `Update-ContentLibraryISOItem` — Update existing Content Library ISO item
- `New-ContentLibraryISOItem` — Create new Content Library ISO item
- `Invoke-ContentLibrarySync` — Trigger sync on subscribed Content Libraries

### OVA/OVF Operations
- `Import-OVAToVM` — Deploy OVA to a VMHost
- `Import-OVAToContentLibrary` — Import OVA directly to Content Library
- `Export-ContentLibraryItemToOVA` — Export Content Library item as OVA
- `Export-VMToOVA` — Export inventory VM as OVA
- `Select-VMwareDeploymentTarget` — Interactive guided infrastructure selection

### Orchestrators (Interactive Workflows)
- `Invoke-UpdateCLVMItem` — Interactive update of Content Library VM item
- `Invoke-UpdateCLISOItem` — Interactive update of Content Library ISO item
- `Invoke-UpdateCLVMBatch` — Batch update of multiple Content Library VM items
- `Invoke-NewCLVMItem` — Interactive creation of Content Library VM item
- `Invoke-NewCLISOItem` — Interactive creation of Content Library ISO item
- `Invoke-ConvertCLItemType` — Convert Content Library item type (OVF ↔ VM Template)
- `Invoke-ImportOVAToVM` — Interactive deployment of OVA to VMHost
- `Invoke-ImportOVAToCLItem` — Interactive import of OVA to Content Library
- `Invoke-ExportCLItemToOVA` — Interactive export of Content Library item as OVA
- `Invoke-ExportVMToOVA` — Interactive export of inventory VM as OVA

## Global Configuration Variables

The module supports global variables for simplified usage:

```powershell
$Global:vCenterList = @("vcenter1.domain.com", "vcenter2.domain.com")
$Global:MyAdminCredential = Get-Credential -Message "vCenter Admin Credential"

# Now you can omit parameters
Connect-vCenters  # Uses global variables
```

## Development & Testing

### Run Pester Tests

```powershell
Invoke-Pester .\tests\xVMTemplateOps.Tests.ps1 -Output Detailed
```

### Validate Module Manifest

```powershell
Test-ModuleManifest .\xVMTemplateOps.psd1
```

## Support & Documentation

For detailed help on any function:

```powershell
Get-Help <FunctionName> -Full
Get-Help <FunctionName> -Examples
Get-Help <FunctionName> -Parameter <ParameterName>
```

## Version History

See [CHANGELOG.md](CHANGELOG.md) for release notes.

## License

See [LICENSE.md](LICENSE.md) for licensing information.

## Author

Marc Mitsialis — `marc.mitsialis@gmail.com`
