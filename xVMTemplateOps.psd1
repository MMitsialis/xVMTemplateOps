@{
    RootModule        = 'xVMTemplateOps.psm1'
    ModuleVersion     = '1.5.0'
    GUID              = '673b29b1-e4fb-4147-bd2e-13b530bec9a4'
    Author            = 'Marc Mitsialis'
    CompanyName       = 'Marc Mitsialis'
    Copyright         = '(c) 2024-2026 Marc Mitsialis. All rights reserved.'
    Description       = 'VMware PowerCLI tools for Technical Deployment Managers: VM inspection and quality control during deployments, golden image maintenance, VM template lifecycle management, and Content Library release cycle orchestration.'
    PowerShellVersion = '7.0'

    RequiredModules   = @(
        @{ ModuleName = 'VMware.VimAutomation.Core';     ModuleVersion = '12.0' }
        @{ ModuleName = 'VMware.VimAutomation.Cis.Core'; ModuleVersion = '12.0' }
    )

    FunctionsToExport = @(
        'Connect-vCenters', 'Disconnect-vCenters', 'Connect-ContentLibraryVIServer', 'Initialize-PowerCLIModules',
        'Get-vmDetails', 'Get-vmwSCSIControllers', 'Get-vmDisksInfo', 'Get-vmDisksDetailed',
        'Get-VmNicsInfo', 'Export-VmDetails', 'Get-UnallocatedStorageLUNS',
        'Get-ContentLibraryItemDetail', 'Test-VMReadyForPublish', 'Update-ContentLibraryVMItem',
        'New-ContentLibraryVMItem', 'Update-ContentLibraryISOItem', 'New-ContentLibraryISOItem',
        'Invoke-ContentLibrarySync',
        'Import-OVAToVM', 'Import-OVAToContentLibrary', 'Export-ContentLibraryItemToOVA',
        'Export-VMToOVA', 'Select-VMwareDeploymentTarget',
        'Invoke-UpdateCLVMItem', 'Invoke-UpdateCLISOItem', 'Invoke-UpdateCLVMBatch',
        'Invoke-NewCLVMItem', 'Invoke-NewCLISOItem', 'Invoke-ConvertCLItemType',
        'Invoke-ImportOVAToVM', 'Invoke-ImportOVAToCLItem', 'Invoke-ExportCLItemToOVA',
        'Invoke-ExportVMToOVA'
    )
    CmdletsToExport   = @()
    VariablesToExport = @()
    AliasesToExport   = @()

    PrivateData = @{
        PSData = @{
            Tags         = @('VMware', 'PowerCLI', 'vSphere', 'ContentLibrary', 'OVA',
                             'GoldenImage', 'TemplateManagement', 'Deployment', 'QualityControl')
            LicenseUri   = 'https://github.com/MMitsialis/xVMTemplateOps/blob/master/LICENSE.md'
            ProjectUri   = 'https://github.com/MMitsialis/xVMTemplateOps'
            ReleaseNotes = 'Initial release as standalone module, extracted from xFunctions.'
        }
    }
}
