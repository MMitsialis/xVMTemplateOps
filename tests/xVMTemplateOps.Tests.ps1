#Requires -Module Pester

BeforeAll {
    Import-Module (Join-Path $PSScriptRoot '..' 'xVMTemplateOps.psd1') -Force -ErrorAction Stop
}

Describe 'xVMTemplateOps Module Structure' {
    It 'Module manifest is valid' {
        Test-ModuleManifest (Join-Path $PSScriptRoot '..' 'xVMTemplateOps.psd1') |
            Should -Not -BeNullOrEmpty
    }
    It 'All FunctionsToExport are present' {
        $manifest = Test-ModuleManifest (Join-Path $PSScriptRoot '..' 'xVMTemplateOps.psd1')
        $exported = Get-Command -Module xVMTemplateOps | Select-Object -ExpandProperty Name
        $manifest.ExportedFunctions.Keys | ForEach-Object { $exported | Should -Contain $_ }
    }
    It 'Public directory has all category files' {
        $public = Join-Path $PSScriptRoot '..' 'Public'
        @('Connection.ps1', 'Inventory.ps1', 'ContentLibrary.ps1', 'OVA.ps1', 'Orchestrators.ps1') |
            ForEach-Object { Join-Path $public $_ | Should -Exist }
    }
}
