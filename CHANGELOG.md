# Changelog

All notable changes to xVMTemplateOps are documented here.

## [1.5.0] — 2026-06-10

### Added
- Initial release as a standalone module, extracted from xFunctions.
- 33 functions across 5 functional areas: Connection, Inventory, Content Library, OVA/OVF, Orchestrators.
- Full git history preserved from xFunctions (VMware PowerCLI development dating back to 2024-05-08).
- PSGallery-ready module manifest with explicit FunctionsToExport, RequiredModules, and comprehensive tags.
- Pester test scaffold in tests/xVMTemplateOps.Tests.ps1.
- Comprehensive README.md with installation instructions, quick-start examples, and function reference.

### Features
- **VM Inspection**: Get comprehensive details on VM configuration, disk layout, network adapters.
- **Quality Control**: Test VMs for readiness before publishing to Content Library.
- **Golden Image Management**: Create, update, and manage VM templates in Content Library.
- **OVA/OVF Operations**: Import and export OVA/OVF templates with support for both local VMs and Content Library items.
- **Orchestrators**: Interactive workflows for deployment and management tasks.
- **Cross-Platform**: PowerShell 7 compatible; functions tested on Windows and Linux.

### Notes
- Requires VMware.VimAutomation.Core (12.0+) and VMware.VimAutomation.Cis.Core (12.0+).
- Functions follow CLAUDE.MD standards with per-function semantic versioning and comprehensive help.
- Email normalization in git history: Mixed-case emails (Marc.Mitsialis@GMail.Com) normalized to lowercase (marc.mitsialis@gmail.com).
