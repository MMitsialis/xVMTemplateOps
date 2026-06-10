function Test-VMReadyForPublish {
<#
.SYNOPSIS
    Validates a VM's state before publishing to a Content Library.

.DESCRIPTION
    Checks for conditions that produce unclean or problematic templates: powered-on
    state, snapshots, connected removable media. Returns one string per issue found.
    An empty array means no issues were detected.

    Called automatically by Update-ContentLibraryVMItem and New-ContentLibraryVMItem,
    but can also be called independently before any publish operation.

.PARAMETER VM
    The VM to validate. Accepts pipeline input.

.INPUTS
    VMware.VimAutomation.ViCore.Types.V1.Inventory.VirtualMachine

.OUTPUTS
    System.String[]

.EXAMPLE
    Get-VM 'RHEL9-Golden' | Test-VMReadyForPublish

.EXAMPLE
    $issues = Test-VMReadyForPublish -VM (Get-VM 'Win2022-Golden')
    if ($issues) { $issues | ForEach-Object { Write-Warning $_ } }

.NOTES
    NAME:       Test-VMReadyForPublish
    AUTHOR:     Marc Mitsialis
    EMAIL:      marc.mitsialis@gmail.com
    LASTEDIT:   2026-04-13
    VERSION:    1.1.0
    REQUIRES:   VMware PowerCLI 12.0 or later
    CHANGELOG:
        1.1.0 (2026-04-13) - BUGFIX: Replaced hard VMware type constraint with [object]+[ValidateScript] to prevent 'Unable to find type' when module loads before PowerCLI
        1.0.0 - Initial release
#>
    [CmdletBinding()]
    [OutputType([string[]])]
    param(
        [Parameter(Mandatory, ValueFromPipeline, ValueFromPipelineByPropertyName)]
        [ValidateNotNull()]
        [ValidateScript({ $_.PSObject.TypeNames -match 'VirtualMachine' }, ErrorMessage = "Parameter must be a VirtualMachine object returned by Get-VM.")]
        [object]$VM
    )

    process {
        $issues = [System.Collections.Generic.List[string]]::new()

        if ($VM.PowerState -ne 'PoweredOff') {
            $issues.Add("VM is '$($VM.PowerState)' — power off for a consistent disk state")
        }

        $snapshots = Get-Snapshot -VM $VM -ErrorAction SilentlyContinue
        if ($snapshots) {
            $issues.Add("VM has $($snapshots.Count) snapshot(s) — remove or consolidate before publishing")
        }

        $connectedCD = Get-CDDrive -VM $VM -ErrorAction SilentlyContinue |
            Where-Object { $_.ConnectionState.Connected }
        if ($connectedCD) {
            $issues.Add("VM has $(@($connectedCD).Count) connected CD/DVD drive(s) — disconnect before publishing")
        }

        $connectedFloppy = Get-FloppyDrive -VM $VM -ErrorAction SilentlyContinue |
            Where-Object { $_.ConnectionState.Connected }
        if ($connectedFloppy) {
            $issues.Add("VM has connected floppy drive(s) — disconnect before publishing")
        }

        Write-Output ($issues.ToArray())
    }
}

function Get-ContentLibraryItemDetail {
<#
.SYNOPSIS
    Returns enriched detail objects for one or more Content Library items.

.DESCRIPTION
    Adds computed properties (Size_GB, library name) to ContentLibraryItem objects
    for reporting, logging, or pipeline use. Accepts items from the pipeline or
    retrieves all items from a named library.

.PARAMETER ContentLibraryItem
    One or more library items to detail. Accepts pipeline input.

.PARAMETER ContentLibraryName
    Retrieve all items from a named library. Mutually exclusive with
    ContentLibraryItem pipeline input.

.INPUTS
    VMware.VimAutomation.ViCore.Types.V1.DatastoreManagement.ContentLibrary.ContentLibraryItem

.OUTPUTS
    System.Management.Automation.PSCustomObject

.EXAMPLE
    Get-ContentLibraryItem -ContentLibrary (Get-ContentLibrary 'VCF Templates') |
        Get-ContentLibraryItemDetail | Format-Table -AutoSize

.EXAMPLE
    Get-ContentLibraryItemDetail -ContentLibraryName 'VCF Templates' |
        Where-Object { $_.ItemType -eq 'vm-template' } |
        Select-Object Name, UID

.NOTES
    NAME:       Get-ContentLibraryItemDetail
    AUTHOR:     Marc Mitsialis
    EMAIL:      marc.mitsialis@gmail.com
    LASTEDIT:   2026-04-13
    VERSION:    1.1.0
    REQUIRES:   VMware PowerCLI 12.0 or later
    CHANGELOG:
        1.1.0 (2026-04-13) - BUGFIX: Replaced hard VMware type constraint with [object[]]+[ValidateScript] to prevent 'Unable to find type' when module loads before PowerCLI
        1.0.0 - Initial release
#>
    [CmdletBinding(DefaultParameterSetName = 'ByItem')]
    [OutputType([PSCustomObject])]
    param(
        [Parameter(Mandatory, ValueFromPipeline, ParameterSetName = 'ByItem')]
        [ValidateNotNull()]
        [ValidateScript({ $_.PSObject.TypeNames -match 'ContentLibraryItem' }, ErrorMessage = "Parameter must be a ContentLibraryItem object returned by Get-ContentLibraryItem.")]
        [object[]]$ContentLibraryItem,

        [Parameter(Mandatory, ParameterSetName = 'ByLibraryName')]
        [ValidateNotNullOrEmpty()]
        [string]$ContentLibraryName
    )

    begin {
        if ($PSCmdlet.ParameterSetName -eq 'ByLibraryName') {
            $lib                = Get-ContentLibrary -Name $ContentLibraryName -ErrorAction Stop
            $ContentLibraryItem = Get-ContentLibraryItem -ContentLibrary $lib -ErrorAction Stop
        }
    }

    process {
        foreach ($item in $ContentLibraryItem) {
            [PSCustomObject]@{
                PSTypeName     = 'GoldenImage.ContentLibraryItemDetail'
                Name           = $item.Name
                UID            = $item.Id
                ItemType       = $item.ItemType
                ContentVersion = $item.ContentVersion
                Size_GB        = [math]::Round($item.Size / 1GB, 2)
                Library        = $item.ContentLibrary.Name
                CreatedOn      = $item.CreationTime
                LastModified   = $item.LastWriteTime
                Description    = $item.Description
            }
        }
    }
}

function Invoke-ContentLibrarySync {
<#
.SYNOPSIS
    Triggers a manual sync on one or more subscribed Content Libraries.

.DESCRIPTION
    Calls Sync-ContentLibrary on subscribed libraries by name or object. Non-subscribed
    libraries are skipped with a warning. Returns a result object per library for
    pipeline processing or reporting.

    Designed to accept output from Update-ContentLibraryVMItem via ForEach-Object in
    end-to-end publish-and-sync pipelines.

.PARAMETER ContentLibrary
    Subscribed Content Library object(s) to sync. Accepts pipeline input by value.

.PARAMETER SubscribedLibraryName
    Name(s) of subscribed libraries to sync.

.INPUTS
    VMware.VimAutomation.ViCore.Types.V1.DatastoreManagement.ContentLibrary.ContentLibrary
    System.String

.OUTPUTS
    System.Management.Automation.PSCustomObject

.EXAMPLE
    Invoke-ContentLibrarySync -SubscribedLibraryName 'DR-VCF-Templates'

.EXAMPLE
    'DR-VCF-Templates', 'Site-B-Templates' | Invoke-ContentLibrarySync

.EXAMPLE
    Get-ContentLibrary | Where-Object { $_.LibraryType -eq 'Subscribed' } |
        Invoke-ContentLibrarySync

.NOTES
    NAME:       Invoke-ContentLibrarySync
    AUTHOR:     Marc Mitsialis
    EMAIL:      marc.mitsialis@gmail.com
    LASTEDIT:   2026-04-13
    VERSION:    1.2.0
    REQUIRES:   VMware PowerCLI 12.0 or later
    CHANGELOG:
        1.2.0 (2026-04-13) - BUGFIX: Replaced hard VMware type constraint with [object[]] to prevent 'Unable to find type' when module loads before PowerCLI
        1.1.0 (2026-04-13) - Added DefaultParameterSetName = 'ByName'; without it, calling with no arguments resolved to __AllParameterSets and silently did nothing
        1.0.0 (2026-04-10) - Initial release
#>
    [CmdletBinding(DefaultParameterSetName = 'ByName')]
    [OutputType([PSCustomObject])]
    param(
        [Parameter(ValueFromPipeline, ParameterSetName = 'ByObject')]
        [ValidateScript({ $_.PSObject.TypeNames -match 'ContentLibrary' }, ErrorMessage = "Parameter must be a ContentLibrary object returned by Get-ContentLibrary.")]
        [object[]]$ContentLibrary,

        [Parameter(ValueFromPipeline, ValueFromPipelineByPropertyName, ParameterSetName = 'ByName')]
        [string[]]$SubscribedLibraryName
    )

    process {
        $libraries = switch ($PSCmdlet.ParameterSetName) {
            'ByObject' { $ContentLibrary }
            'ByName'   { $SubscribedLibraryName | ForEach-Object { Get-ContentLibrary -Name $_ -ErrorAction Stop } }
        }

        foreach ($lib in $libraries) {
            if ($lib.LibraryType -ne 'Subscribed') {
                Write-Warning "[$($MyInvocation.MyCommand)] '$($lib.Name)' is not a subscribed library — skipping"
                continue
            }

            Write-Verbose "[$($MyInvocation.MyCommand)] Syncing '$($lib.Name)'"
            $startTime = [datetime]::UtcNow

            try {
                Sync-ContentLibrary -ContentLibrary $lib -ErrorAction Stop
                $duration = [datetime]::UtcNow - $startTime

                Write-Output ([PSCustomObject]@{
                    Library    = $lib.Name
                    Status     = 'Synced'
                    Duration_s = [math]::Round($duration.TotalSeconds, 1)
                    SyncedAt   = [datetime]::Now
                })
            } catch {
                $duration = [datetime]::UtcNow - $startTime
                Write-Error "[$($MyInvocation.MyCommand)] Sync failed for '$($lib.Name)': $_"
                Write-Output ([PSCustomObject]@{
                    Library    = $lib.Name
                    Status     = 'Failed'
                    Duration_s = [math]::Round($duration.TotalSeconds, 1)
                    SyncedAt   = $null
                    Error      = $_.Exception.Message
                })
            }
        }
    }
}

function Update-ContentLibraryVMItem {
<#
.SYNOPSIS
    Updates an existing Content Library VM-based item with new content from a source VM.

.DESCRIPTION
    Publishes a VM to an existing Content Library item using Set-ContentLibraryItem,
    preserving the item's UID and incrementing its ContentVersion. Supports both
    'ovf' and 'vm-template' item types.

    The source VM should be powered off before calling this function to ensure a
    consistent disk state. The function validates VM readiness and emits warnings
    for conditions (snapshots, connected media) that may produce unclean templates.

    Outputs the updated ContentLibraryItem object to the pipeline on success,
    enabling downstream processing such as sync triggers or audit reporting.

.PARAMETER ContentLibraryItem
    The existing Content Library item to update. Accepts pipeline input by value or
    by property name. Retrieve with Get-ContentLibraryItem.

.PARAMETER VM
    The source VM whose content will be published to the library item.

.PARAMETER ItemType
    The item type to publish as: 'ovf' (recommended for VCF) or 'vm-template'.
    Defaults to 'ovf'. Should match the existing item's type; changing type in an
    update is supported by Set-ContentLibraryItem but verify VCF compatibility.

.PARAMETER Notes
    Updated notes to set on the item. Accepts a single string or a string array;
    array elements are joined with newlines to produce multi-line notes.
    Omit to retain the existing notes.

.PARAMETER Force
    Suppresses the powered-on VM confirmation prompt. Use in automation pipelines
    where VM state is validated upstream.

.INPUTS
    VMware.VimAutomation.ViCore.Types.V1.DatastoreManagement.ContentLibrary.ContentLibraryItem

.OUTPUTS
    VMware.VimAutomation.ViCore.Types.V1.DatastoreManagement.ContentLibrary.ContentLibraryItem

.EXAMPLE
    Get-ContentLibraryItem -Name 'RHEL9-Base' -ContentLibrary (Get-ContentLibrary 'VCF Templates') |
        Update-ContentLibraryVMItem -VM (Get-VM 'RHEL9-Golden') -ItemType 'ovf'

    Updates the RHEL9-Base library item from the RHEL9-Golden VM using OVF format.

.EXAMPLE
    $desc = "April 2026 patch cycle — $(Get-Date -Format 'yyyy-MM-dd')"
    Get-ContentLibraryItem -ContentLibrary (Get-ContentLibrary 'VCF Templates') |
        Where-Object { $_.Name -like 'RHEL*' } |
        Update-ContentLibraryVMItem -VM (Get-VM 'RHEL9-Golden') -ItemType 'ovf' -Notes $desc

    Pipeline: updates multiple items from the same source VM.

.EXAMPLE
    Get-ContentLibraryItem -Name 'RHEL9-Base' -ContentLibrary (Get-ContentLibrary 'VCF Templates') |
        Update-ContentLibraryVMItem -VM (Get-VM 'RHEL9-Golden') -ItemType 'ovf' |
        ForEach-Object { Invoke-ContentLibrarySync -SubscribedLibraryName 'DR-VCF-Templates' }

    Pipeline: update item then trigger sync on a subscribed library.

.NOTES
    NAME:       Update-ContentLibraryVMItem
    AUTHOR:     Marc Mitsialis
    EMAIL:      marc.mitsialis@gmail.com
    LASTEDIT:   2026-04-13
    VERSION:    1.3.2
    REQUIRES:   VMware PowerCLI 12.0 or later
    CHANGELOG:
        1.3.2 (2026-04-13) - BUGFIX: Renamed -Description parameter to -Notes for parity with underlying PowerCLI cmdlet
        1.3.1 (2026-04-13) - BUGFIX: Fixed 'parameter set cannot be resolved' — Set-ContentLibraryItem -ItemType and -Notes are incompatible with -VM; content update and notes update now issued as two separate calls; $ItemType is intentionally not forwarded to the cmdlet
        1.3.0 (2026-04-13) - BUGFIX: Replaced hard VMware type constraints on $ContentLibraryItem and $VM with [object]+[ValidateScript] to prevent 'Unable to find type' when module loads before PowerCLI
        1.2.0 - Description join changed from [System.Environment]::NewLine to "`n" for consistent cross-platform LF output
        1.1.0 - Description parameter changed to [string[]] for multi-line support; array joined with newlines before API call
        1.0.0 - Initial release; refactored from standalone script to Advanced Function for module inclusion
#>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'Medium')]
    [OutputType('VMware.VimAutomation.ViCore.Types.V1.DatastoreManagement.ContentLibrary.ContentLibraryItem')]
    param(
        [Parameter(Mandatory, ValueFromPipeline, ValueFromPipelineByPropertyName)]
        [ValidateNotNull()]
        [ValidateScript({ $_.PSObject.TypeNames -match 'ContentLibraryItem' }, ErrorMessage = "Parameter must be a ContentLibraryItem object returned by Get-ContentLibraryItem.")]
        [object]$ContentLibraryItem,

        [Parameter(Mandatory)]
        [ValidateNotNull()]
        [ValidateScript({ $_.PSObject.TypeNames -match 'VirtualMachine' }, ErrorMessage = "Parameter must be a VirtualMachine object returned by Get-VM.")]
        [object]$VM,

        [Parameter()]
        [ValidateSet('ovf', 'vm-template')]
        [string]$ItemType = 'ovf',

        [Parameter()]
        [string[]]$Notes,

        [Parameter()]
        [switch]$Force
    )

    begin {
        Write-Verbose "[$($MyInvocation.MyCommand)] Source VM: '$($VM.Name)', ItemType: '$ItemType'"

        # Validate VM state once — applies to all pipeline items
        $vmIssues = Test-VMReadyForPublish -VM $VM
        if ($vmIssues.Count -gt 0) {
            Write-Warning "[$($MyInvocation.MyCommand)] VM readiness issues for '$($VM.Name)':"
            $vmIssues | ForEach-Object { Write-Warning "  - $_" }
        }

        if ($VM.PowerState -ne 'PoweredOff' -and -not $Force) {
            $msg = "VM '$($VM.Name)' is '$($VM.PowerState)'. Best practice is to power off first."
            if (-not $PSCmdlet.ShouldContinue($msg, 'Continue with powered-on VM?')) {
                throw "Operation cancelled — VM is not powered off. Use -Force to bypass."
            }
        }
    }

    process {
        $itemName        = $ContentLibraryItem.Name
        $previousUID     = $ContentLibraryItem.Id
        $previousVersion = $ContentLibraryItem.ContentVersion
        $previousSize    = $ContentLibraryItem.Size

        Write-Verbose "[$($MyInvocation.MyCommand)] Processing: '$itemName' (UID: $previousUID, Version: $previousVersion)"

        if (-not $PSCmdlet.ShouldProcess(
                "Content Library item '$itemName'",
                "Update with VM '$($VM.Name)' as '$ItemType'")) {
            return
        }

        # Set-ContentLibraryItem's VM parameter set does not accept -ItemType or -Notes;
        # those belong to the file/URI parameter sets. Content update (VM) and metadata
        # update (Notes) must therefore be issued as two separate calls.
        # $ItemType is intentionally not passed — the published format is determined by
        # the source VM's configuration, not by a cmdlet parameter.
        $updateParams = @{
            ContentLibraryItem = $ContentLibraryItem
            VM                 = $VM
            ErrorAction        = 'Stop'
        }

        try {
            $startTime   = [datetime]::UtcNow
            $updatedItem = Set-ContentLibraryItem @updateParams

            # Update notes in a separate call if provided — the VM set doesn't support -Notes
            if ($PSBoundParameters.ContainsKey('Notes')) {
                $updatedItem = Set-ContentLibraryItem -ContentLibraryItem $updatedItem `
                    -Notes ($Notes -join "`n") -ErrorAction Stop
            }

            $duration = [datetime]::UtcNow - $startTime

            if ($updatedItem.Id -ne $previousUID) {
                Write-Warning "[$($MyInvocation.MyCommand)] UID changed for '$itemName' — expected preservation. Verify Set-ContentLibraryItem was used, not New-ContentLibraryItem."
            }

            Write-Verbose ("[$($MyInvocation.MyCommand)] '$itemName' updated: " +
                "v$previousVersion -> v$($updatedItem.ContentVersion), " +
                "{0:N2} GB -> {1:N2} GB, {2:N1} min" -f
                ($previousSize / 1GB), ($updatedItem.Size / 1GB), $duration.TotalMinutes)

            Write-Output $updatedItem

        } catch {
            $PSCmdlet.WriteError(
                [System.Management.Automation.ErrorRecord]::new(
                    $_.Exception,
                    'UpdateContentLibraryVMItemFailed',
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

function Update-ContentLibraryISOItem {
<#
.SYNOPSIS
    Updates an existing ISO Content Library item with a new ISO file.

.DESCRIPTION
    Opens a Content Library update session on an existing ISO item, uploads the
    replacement ISO file, and completes the session. The item UID is preserved and
    ContentVersion is incremented.

    Uses the CIS REST service layer (Get-CisService) included with PowerCLI.
    Requires an active Connect-VIServer session with CIS endpoint access.

    Any orphaned update session is automatically cancelled and deleted if an error
    occurs before the session is completed.

.PARAMETER ContentLibraryItem
    The existing ISO Content Library item to update. Accepts pipeline input.
    Retrieve with Get-ContentLibraryItem.

.PARAMETER ISOPath
    Full path to the local ISO file to upload as replacement content.

.INPUTS
    VMware.VimAutomation.ViCore.Types.V1.DatastoreManagement.ContentLibrary.ContentLibraryItem

.OUTPUTS
    VMware.VimAutomation.ViCore.Types.V1.DatastoreManagement.ContentLibrary.ContentLibraryItem

.EXAMPLE
    # Windows path
    Get-ContentLibraryItem -Name 'RHEL9-Boot' -ContentLibrary (Get-ContentLibrary 'ISOs') |
        Update-ContentLibraryISOItem -ISOPath 'D:\ISOs\rhel-9.4-x86_64-boot.iso'

.EXAMPLE
    # Linux path
    Get-ContentLibraryItem -Name 'RHEL9-Boot' -ContentLibrary (Get-ContentLibrary 'ISOs') |
        Update-ContentLibraryISOItem -ISOPath '/data/ISOs/rhel-9.4-x86_64-boot.iso' -Verbose

.NOTES
    NAME:       Update-ContentLibraryISOItem
    AUTHOR:     Marc Mitsialis
    EMAIL:      marc.mitsialis@gmail.com
    LASTEDIT:   2026-04-13
    VERSION:    1.2.0
    REQUIRES:   VMware PowerCLI 12.0 or later, CIS endpoint access (vCenter 7.0+)
    CHANGELOG:
        1.2.0 (2026-04-13) - BUGFIX: Replaced hard VMware type constraint on $ContentLibraryItem with [object]+[ValidateScript] to prevent 'Unable to find type' when module loads before PowerCLI
        1.1.0 - Replaced HttpWebRequest with HttpClient for reliable cross-platform SSL on Linux/.NET 6+
        1.0.0 - Initial release
#>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'Medium')]
    [OutputType('VMware.VimAutomation.ViCore.Types.V1.DatastoreManagement.ContentLibrary.ContentLibraryItem')]
    param(
        [Parameter(Mandatory, ValueFromPipeline, ValueFromPipelineByPropertyName)]
        [ValidateNotNull()]
        [ValidateScript({ $_.PSObject.TypeNames -match 'ContentLibraryItem' }, ErrorMessage = "Parameter must be a ContentLibraryItem object returned by Get-ContentLibraryItem.")]
        [object]$ContentLibraryItem,

        [Parameter(Mandatory)]
        [ValidateScript({
            if (-not (Test-Path -LiteralPath $_ -PathType Leaf)) {
                throw "ISO file not found: '$_'"
            }
            if ([System.IO.Path]::GetExtension($_) -ine '.iso') {
                throw "File must have .iso extension: '$_'"
            }
            $true
        })]
        [string]$ISOPath
    )

    begin {
        Write-Verbose "[$($MyInvocation.MyCommand)] Connecting to CIS services"
        try {
            $sessionSvc = Get-CisService -Name 'com.vmware.content.library.item.update_session' -ErrorAction Stop
            $fileSvc    = Get-CisService -Name 'com.vmware.content.library.item.updatesession.file' -ErrorAction Stop
        } catch {
            throw "Failed to connect to CIS services. Verify Connect-VIServer includes CIS endpoint. Error: $_"
        }
    }

    process {
        $itemName    = $ContentLibraryItem.Name
        $previousUID = $ContentLibraryItem.Id
        $isoFileName = [System.IO.Path]::GetFileName($ISOPath)

        Write-Verbose "[$($MyInvocation.MyCommand)] Processing: '$itemName' (UID: $previousUID)"
        Write-Verbose "[$($MyInvocation.MyCommand)] Source ISO: '$isoFileName'"

        if (-not $PSCmdlet.ShouldProcess(
                "Content Library ISO item '$itemName'",
                "Replace content with '$isoFileName'")) {
            return
        }

        $sessionId = $null

        try {
            # 1. Create update session
            $sessionSpec = $sessionSvc.Help.create.create_spec.Create()
            $sessionSpec.library_item_id = $previousUID
            $sessionId = $sessionSvc.create([guid]::NewGuid().ToString(), $sessionSpec)
            Write-Verbose "[$($MyInvocation.MyCommand)] Update session created: $sessionId"

            # 2. Declare file for upload (PUSH mode — caller uploads to the provided URI)
            $fileSpec             = $fileSvc.Help.add.file_spec.Create()
            $fileSpec.name        = $isoFileName
            $fileSpec.source_type = 'PUSH'
            $fileInfo             = $fileSvc.add($sessionId, $fileSpec)
            $uploadUri            = $fileInfo.upload_endpoint.uri
            Write-Verbose "[$($MyInvocation.MyCommand)] Upload URI obtained"

            # 3. Upload the ISO via HTTP PUT
            # Uses HttpClient (not legacy HttpWebRequest) for reliable cross-platform SSL handling
            # on both Windows and Linux under .NET 6+. DangerousAcceptAnyServerCertificateValidator
            # mirrors Connect-VIServer certificate acceptance for the vCenter upload endpoint.
            $handler = [System.Net.Http.HttpClientHandler]::new()
            $handler.ServerCertificateCustomValidationCallback = `
                [System.Net.Http.HttpClientHandler]::DangerousAcceptAnyServerCertificateValidator
            $httpClient = [System.Net.Http.HttpClient]::new($handler)
            try {
                $fileStream = [System.IO.File]::OpenRead($ISOPath)
                try {
                    $content = [System.Net.Http.StreamContent]::new($fileStream)
                    $content.Headers.ContentType = `
                        [System.Net.Http.Headers.MediaTypeHeaderValue]::new('application/octet-stream')
                    $putResponse = $httpClient.PutAsync($uploadUri, $content).GetAwaiter().GetResult()
                    $putResponse.EnsureSuccessStatusCode()
                    Write-Verbose "[$($MyInvocation.MyCommand)] ISO upload complete ($([math]::Round($fileStream.Length / 1MB, 1)) MB)"
                } finally {
                    $fileStream.Dispose()
                }
            } finally {
                $httpClient.Dispose()
                $handler.Dispose()
            }

            # 4. Validate all files are in READY state before completing
            $uploadedFiles = $fileSvc.list($sessionId)
            $pending       = $uploadedFiles | Where-Object { $_.status -ne 'READY' }
            if ($pending) {
                throw "Upload validation failed — files not in READY state: $($pending.name -join ', ')"
            }

            # 5. Complete the session — ContentVersion increments
            $sessionSvc.complete($sessionId)
            $sessionId = $null  # Null out so the finally block does not cancel a completed session
            Write-Verbose "[$($MyInvocation.MyCommand)] Update session completed"

            # 6. Retrieve and return the updated item
            $updatedItem = Get-ContentLibraryItem -Id $previousUID -ErrorAction Stop
            Write-Verbose "[$($MyInvocation.MyCommand)] '$itemName' updated to version $($updatedItem.ContentVersion)"
            Write-Output $updatedItem

        } catch {
            $PSCmdlet.WriteError(
                [System.Management.Automation.ErrorRecord]::new(
                    $_.Exception,
                    'UpdateContentLibraryISOItemFailed',
                    [System.Management.Automation.ErrorCategory]::NotSpecified,
                    $ContentLibraryItem
                )
            )
        } finally {
            # Cancel and clean up any session that did not reach completion
            if ($null -ne $sessionId) {
                Write-Warning "[$($MyInvocation.MyCommand)] Cancelling orphaned session '$sessionId'"
                try { $sessionSvc.cancel($sessionId) } catch { <# suppress — best effort #> }
                try { $sessionSvc.delete($sessionId) } catch { <# suppress — best effort #> }
            }
        }
    }

    end {
        Write-Verbose "[$($MyInvocation.MyCommand)] Complete."
    }
}

function New-ContentLibraryVMItem {
<#
.SYNOPSIS
    Creates a new VM-based item (ovf or vm-template) in a Content Library.

.DESCRIPTION
    Publishes a VM as a new Content Library item using New-ContentLibraryItem. The
    resulting item receives a new UID with ContentVersion starting at 1.

    Use this for new OS versions, first-time template creation, or when an ItemType
    change is required (delete old item first; UID changes).

    Accepts a ContentLibrary object from the pipeline, enabling bulk creation across
    multiple libraries from a single VM source.

.PARAMETER ContentLibrary
    The target Content Library. Accepts pipeline input by value.
    Retrieve with Get-ContentLibrary.

.PARAMETER VM
    The source VM to publish.

.PARAMETER Name
    Name of the new Content Library item.

.PARAMETER ItemType
    Item format: 'ovf' (recommended for VCF) or 'vm-template'. Defaults to 'ovf'.

.PARAMETER Notes
    Notes for the new item. Accepts a single string or a string array;
    array elements are joined with newlines to produce multi-line notes.

.PARAMETER Location
    Optional. The compute resource (Cluster, VMHost, or ResourcePool) where the
    vm-template inventory object will be registered. Required only when
    ItemType is 'vm-template'. If omitted, the function auto-resolves the Location
    from the Content Library's backing datastore via the CIS service — this requires
    an active CIS session (established by Connect-ContentLibraryVIServer). If CIS
    is unavailable, provide this parameter explicitly.
    Ignored when ItemType is 'ovf'.

.PARAMETER Force
    Suppresses the powered-on VM confirmation prompt.

.INPUTS
    VMware.VimAutomation.ViCore.Types.V1.DatastoreManagement.ContentLibrary.ContentLibrary

.OUTPUTS
    VMware.VimAutomation.ViCore.Types.V1.DatastoreManagement.ContentLibrary.ContentLibraryItem

.EXAMPLE
    Get-ContentLibrary -Name 'VCF Templates' |
        New-ContentLibraryVMItem -VM (Get-VM 'RHEL10-Golden') -Name 'RHEL10-Base' `
            -ItemType 'ovf' -Notes 'RHEL 10 base template — April 2026'

.EXAMPLE
    # Publish the same VM to multiple libraries
    'VCF Templates', 'DR-Templates' | ForEach-Object { Get-ContentLibrary -Name $_ } |
        New-ContentLibraryVMItem -VM (Get-VM 'Ubuntu24-Golden') `
            -Name 'Ubuntu24-Base' -ItemType 'ovf'

.EXAMPLE
    # vm-template with explicit Location (use when CIS session is not available)
    Get-ContentLibrary -Name 'VCF Templates' |
        New-ContentLibraryVMItem -VM (Get-VM 'RHEL10-Golden') -Name 'RHEL10-Base' `
            -ItemType 'vm-template' -Location (Get-Cluster 'Production-Cluster')

.NOTES
    NAME:       New-ContentLibraryVMItem
    AUTHOR:     Marc Mitsialis
    EMAIL:      marc.mitsialis@gmail.com
    LASTEDIT:   2026-04-13
    VERSION:    1.4.1
    REQUIRES:   VMware PowerCLI 12.0 or later
    CHANGELOG:
        1.4.1 (2026-04-13) - BUGFIX: Fixed -Location ValidateScript — was matching vSphere API MoRef types (ClusterComputeResource, HostSystem) instead of PowerCLI wrapper types (Cluster, VMHost, ResourcePool)
        1.4.0 (2026-04-13) - Added optional -Location parameter for vm-template; CIS auto-resolve is now the fallback when -Location is omitted; clear error directs user to -Location when CIS session is unavailable
        1.3.5 (2026-04-13) - BUGFIX: Fixed vm-template -Location derivation — ContentLibrary.DatastoreId is null; now uses CIS 'com.vmware.content.library' service to read storage_backings.datastore_id, then Get-VMHost -Datastore and VMHost.Parent to resolve Cluster or VMHost
        1.3.4 (2026-04-13) - BUGFIX: Fixed vm-template -Location derivation — Get-Cluster has no -Datastore parameter; attempted VM compute hierarchy approach (superseded by 1.3.5)
        1.3.3 (2026-04-13) - BUGFIX: Fixed vm-template -Location derivation — Datacenter not valid; attempted ContentLibrary.DatastoreId approach (superseded by 1.3.4)
        1.3.2 (2026-04-13) - BUGFIX: Renamed -Description parameter to -Notes for parity with underlying PowerCLI cmdlet
        1.3.1 (2026-04-13) - BUGFIX: Fixed 'parameter set cannot be resolved' — New-ContentLibraryItem -ItemType is incompatible with -VM; ovf now uses VM-only set, vm-template uses -VMTemplate switch with auto-derived -Location; corrected -Description key to -Notes
        1.3.0 (2026-04-13) - BUGFIX: Replaced hard VMware type constraints on $ContentLibrary and $VM with [object]+[ValidateScript] to prevent 'Unable to find type' when module loads before PowerCLI
        1.2.0 - Description join changed from [System.Environment]::NewLine to "`n" for consistent cross-platform LF output
        1.1.0 - Description parameter changed to [string[]] for multi-line support; array joined with newlines before API call
        1.0.0 - Initial release
#>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'Low')]
    [OutputType('VMware.VimAutomation.ViCore.Types.V1.DatastoreManagement.ContentLibrary.ContentLibraryItem')]
    param(
        [Parameter(Mandatory, ValueFromPipeline, ValueFromPipelineByPropertyName)]
        [ValidateNotNull()]
        [ValidateScript({ $_.PSObject.TypeNames -match 'ContentLibrary' }, ErrorMessage = "Parameter must be a ContentLibrary object returned by Get-ContentLibrary.")]
        [object]$ContentLibrary,

        [Parameter(Mandatory)]
        [ValidateNotNull()]
        [ValidateScript({ $_.PSObject.TypeNames -match 'VirtualMachine' }, ErrorMessage = "Parameter must be a VirtualMachine object returned by Get-VM.")]
        [object]$VM,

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
            # Match against PowerCLI wrapper type names (e.g. ...Inventory.Cluster, ...Inventory.VMHost)
            # not the underlying vSphere API MoRef types (ClusterComputeResource, HostSystem)
            if (-not ($_.PSObject.TypeNames | Where-Object { $_ -match 'Cluster|VMHost|ResourcePool' })) {
                throw "Location must be a Cluster, VMHost, or ResourcePool object returned by Get-Cluster, Get-VMHost, or Get-ResourcePool."
            }
            $true
        })]
        [object]$Location,

        [Parameter()]
        [switch]$Force
    )

    begin {
        Write-Verbose "[$($MyInvocation.MyCommand)] Source VM: '$($VM.Name)', ItemType: '$ItemType'"

        $vmIssues = Test-VMReadyForPublish -VM $VM
        if ($vmIssues.Count -gt 0) {
            Write-Warning "[$($MyInvocation.MyCommand)] VM readiness issues for '$($VM.Name)':"
            $vmIssues | ForEach-Object { Write-Warning "  - $_" }
        }

        if ($VM.PowerState -ne 'PoweredOff' -and -not $Force) {
            $msg = "VM '$($VM.Name)' is '$($VM.PowerState)'. Best practice is to power off first."
            if (-not $PSCmdlet.ShouldContinue($msg, 'Continue with powered-on VM?')) {
                throw "Operation cancelled — VM is not powered off. Use -Force to bypass."
            }
        }
    }

    process {
        $libName = $ContentLibrary.Name
        Write-Verbose "[$($MyInvocation.MyCommand)] Creating '$Name' in '$libName' as '$ItemType'"

        # Warn on duplicate name — New-ContentLibraryItem will still succeed
        $existing = Get-ContentLibraryItem -Name $Name -ContentLibrary $ContentLibrary -ErrorAction SilentlyContinue
        if ($existing) {
            Write-Warning "[$($MyInvocation.MyCommand)] Item '$Name' already exists in '$libName' (UID: $($existing.Id)). A duplicate will be created with a new UID."
        }

        if (-not $PSCmdlet.ShouldProcess(
                "Content Library '$libName'",
                "Create new '$ItemType' item '$Name' from VM '$($VM.Name)'")) {
            return
        }

        # New-ContentLibraryItem has separate parameter sets for OVF (VM only) and
        # VMTemplate (VM + Location + -VMTemplate switch). -ItemType is only valid in
        # the file/URI parameter sets — it cannot be combined with -VM.
        $createParams = @{
            ContentLibrary = $ContentLibrary
            VM             = $VM
            Name           = $Name
            ErrorAction    = 'Stop'
        }
        if ($ItemType -eq 'vm-template') {
            # New-ContentLibraryItem VMTemplate set requires -Location as a Cluster, VMHost, or
            # ResourcePool. Resolution order:
            #   1. Explicit -Location parameter (always wins)
            #   2. CIS auto-resolve: read storage_backings.datastore_id from the library service,
            #      find a VMHost with that datastore mounted, walk up to its cluster if present
            #   3. Hard error directing the user to provide -Location explicitly
            $resolvedLocation = $null

            if ($PSBoundParameters.ContainsKey('Location')) {
                $resolvedLocation = $Location
                Write-Verbose "[$($MyInvocation.MyCommand)] Using explicit -Location: '$($resolvedLocation.Name)'"
            } else {
                Write-Verbose "[$($MyInvocation.MyCommand)] No -Location provided — attempting CIS auto-resolve"
                try {
                    $libSvc    = Get-CisService -Name 'com.vmware.content.library' -ErrorAction Stop
                    $libDetail = $libSvc.get($ContentLibrary.Id)

                    # Extract first DATASTORE-type backing (covers VMFS, NFS, vSAN)
                    $datastoreId = $null
                    foreach ($backing in $libDetail.storage_backings) {
                        if ($backing.type -eq 'DATASTORE' -and $backing.datastore_id) {
                            $datastoreId = $backing.datastore_id
                            break
                        }
                    }

                    if ($datastoreId) {
                        $clDatastore = Get-Datastore -Id $datastoreId -ErrorAction Stop
                        Write-Verbose "[$($MyInvocation.MyCommand)] Content Library datastore: '$($clDatastore.Name)'"

                        # Find a host with the datastore mounted, then prefer its parent cluster
                        $clVMHost = Get-VMHost -Datastore $clDatastore -ErrorAction SilentlyContinue |
                            Select-Object -First 1
                        if ($clVMHost) {
                            $resolvedLocation = if ($clVMHost.Parent.PSObject.TypeNames -match 'Cluster') {
                                Write-Verbose "[$($MyInvocation.MyCommand)] CIS resolved cluster '$($clVMHost.Parent.Name)'"
                                $clVMHost.Parent
                            } else {
                                Write-Verbose "[$($MyInvocation.MyCommand)] CIS resolved standalone host '$($clVMHost.Name)'"
                                $clVMHost
                            }
                        }
                    }
                } catch {
                    Write-Verbose "[$($MyInvocation.MyCommand)] CIS auto-resolve failed: $_"
                }
            }

            if (-not $resolvedLocation) {
                throw ("Cannot determine -Location for vm-template type. CIS auto-resolve failed or no active CIS session. " +
                       "Provide -Location explicitly: -Location (Get-Cluster 'ClusterName') " +
                       "or connect via Connect-ContentLibraryVIServer before calling this function.")
            }

            $createParams['VMTemplate'] = $true
            $createParams['Location']   = $resolvedLocation
        }
        if ($PSBoundParameters.ContainsKey('Notes')) {
            $createParams['Notes'] = $Notes -join "`n"
        }

        try {
            $startTime = [datetime]::UtcNow
            $newItem   = New-ContentLibraryItem @createParams
            $duration  = [datetime]::UtcNow - $startTime

            Write-Verbose ("[$($MyInvocation.MyCommand)] Created '$($newItem.Name)': UID=$($newItem.Id), " +
                "v$($newItem.ContentVersion), {0:N2} GB, {1:N1} min" -f
                ($newItem.Size / 1GB), $duration.TotalMinutes)

            Write-Output $newItem

        } catch {
            $PSCmdlet.WriteError(
                [System.Management.Automation.ErrorRecord]::new(
                    $_.Exception,
                    'NewContentLibraryVMItemFailed',
                    [System.Management.Automation.ErrorCategory]::NotSpecified,
                    $ContentLibrary
                )
            )
        }
    }

    end {
        Write-Verbose "[$($MyInvocation.MyCommand)] Complete."
    }
}

function New-ContentLibraryISOItem {
<#
.SYNOPSIS
    Creates a new ISO item in a Content Library from a local ISO file.

.DESCRIPTION
    Creates a new Content Library item of type 'iso' and uploads the specified local
    ISO file using the Content Library update-session API. Returns the new
    ContentLibraryItem on the pipeline.

    If the upload fails after the empty item has been created, the orphaned item is
    automatically removed to avoid leaving incomplete content in the library.

    Uses the CIS REST service layer (Get-CisService) included with PowerCLI.
    Requires an active Connect-VIServer session with CIS endpoint access.

.PARAMETER ContentLibrary
    The target Content Library. Accepts pipeline input by value.
    Retrieve with Get-ContentLibrary.

.PARAMETER Name
    Name of the new Content Library ISO item.

.PARAMETER ISOPath
    Full path to the local ISO file to upload.

.PARAMETER Description
    Description for the new item. Accepts a single string or a string array;
    array elements are joined with newlines to produce a multi-line description.

.INPUTS
    VMware.VimAutomation.ViCore.Types.V1.DatastoreManagement.ContentLibrary.ContentLibrary

.OUTPUTS
    VMware.VimAutomation.ViCore.Types.V1.DatastoreManagement.ContentLibrary.ContentLibraryItem

.EXAMPLE
    # Windows path
    Get-ContentLibrary -Name 'ISOs' |
        New-ContentLibraryISOItem -Name 'RHEL10-Boot' `
            -ISOPath 'D:\ISOs\rhel-10.0-x86_64-boot.iso' `
            -Description 'RHEL 10.0 boot media'

.EXAMPLE
    # Linux path
    Get-ContentLibrary -Name 'ISOs' |
        New-ContentLibraryISOItem -Name 'RHEL10-Boot' `
            -ISOPath '/data/ISOs/rhel-10.0-x86_64-boot.iso' `
            -Description 'RHEL 10.0 boot media'

.EXAMPLE
    # Upload a folder of ISOs to a library (cross-platform — use native path style)
    $lib = Get-ContentLibrary -Name 'ISOs'
    Get-ChildItem '/data/ISOs/' -Filter '*.iso' | ForEach-Object {
        $lib | New-ContentLibraryISOItem -Name $_.BaseName -ISOPath $_.FullName
    }

.NOTES
    NAME:       New-ContentLibraryISOItem
    AUTHOR:     Marc Mitsialis
    EMAIL:      marc.mitsialis@gmail.com
    LASTEDIT:   2026-04-13
    VERSION:    1.3.0
    REQUIRES:   VMware PowerCLI 12.0 or later, CIS endpoint access (vCenter 7.0+)
    CHANGELOG:
        1.3.0 (2026-04-13) - BUGFIX: Replaced hard VMware type constraint on $ContentLibrary with [object]+[ValidateScript] to prevent 'Unable to find type' when module loads before PowerCLI
        1.2.0 - Replaced HttpWebRequest with HttpClient for reliable cross-platform SSL on Linux/.NET 6+; Description join changed to "`n" for consistent LF output
        1.1.0 - Description parameter changed to [string[]] for multi-line support; array joined with newlines before API call
        1.0.0 - Initial release
#>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'Low')]
    [OutputType('VMware.VimAutomation.ViCore.Types.V1.DatastoreManagement.ContentLibrary.ContentLibraryItem')]
    param(
        [Parameter(Mandatory, ValueFromPipeline, ValueFromPipelineByPropertyName)]
        [ValidateNotNull()]
        [ValidateScript({ $_.PSObject.TypeNames -match 'ContentLibrary' }, ErrorMessage = "Parameter must be a ContentLibrary object returned by Get-ContentLibrary.")]
        [object]$ContentLibrary,

        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$Name,

        [Parameter(Mandatory)]
        [ValidateScript({
            if (-not (Test-Path -LiteralPath $_ -PathType Leaf)) {
                throw "ISO file not found: '$_'"
            }
            if ([System.IO.Path]::GetExtension($_) -ine '.iso') {
                throw "File must have .iso extension: '$_'"
            }
            $true
        })]
        [string]$ISOPath,

        [Parameter()]
        [string[]]$Description
    )

    begin {
        Write-Verbose "[$($MyInvocation.MyCommand)] Connecting to CIS services"
        try {
            $itemSvc    = Get-CisService -Name 'com.vmware.content.library.item' -ErrorAction Stop
            $sessionSvc = Get-CisService -Name 'com.vmware.content.library.item.update_session' -ErrorAction Stop
            $fileSvc    = Get-CisService -Name 'com.vmware.content.library.item.updatesession.file' -ErrorAction Stop
        } catch {
            throw "Failed to connect to CIS services. Verify Connect-VIServer includes CIS endpoint. Error: $_"
        }
    }

    process {
        $libName     = $ContentLibrary.Name
        $isoFileName = [System.IO.Path]::GetFileName($ISOPath)

        Write-Verbose "[$($MyInvocation.MyCommand)] Creating ISO item '$Name' in '$libName'"

        if (-not $PSCmdlet.ShouldProcess(
                "Content Library '$libName'",
                "Create new ISO item '$Name' from '$isoFileName'")) {
            return
        }

        $sessionId = $null
        $newItemId = $null

        try {
            # 1. Create the empty library item
            $itemSpec             = $itemSvc.Help.create.create_spec.Create()
            $itemSpec.library_id  = $ContentLibrary.Id
            $itemSpec.name        = $Name
            $itemSpec.type        = 'iso'
            if ($PSBoundParameters.ContainsKey('Description')) {
                $itemSpec.description = $Description -join "`n"
            }
            $newItemId = $itemSvc.create([guid]::NewGuid().ToString(), $itemSpec)
            Write-Verbose "[$($MyInvocation.MyCommand)] Empty ISO item created: $newItemId"

            # 2. Create update session to upload content
            $sessionSpec                 = $sessionSvc.Help.create.create_spec.Create()
            $sessionSpec.library_item_id = $newItemId
            $sessionId = $sessionSvc.create([guid]::NewGuid().ToString(), $sessionSpec)
            Write-Verbose "[$($MyInvocation.MyCommand)] Update session created: $sessionId"

            # 3. Declare the file (PUSH mode)
            $fileSpec             = $fileSvc.Help.add.file_spec.Create()
            $fileSpec.name        = $isoFileName
            $fileSpec.source_type = 'PUSH'
            $fileInfo             = $fileSvc.add($sessionId, $fileSpec)
            $uploadUri            = $fileInfo.upload_endpoint.uri
            Write-Verbose "[$($MyInvocation.MyCommand)] Upload URI obtained"

            # 4. Upload the ISO via HTTP PUT
            # Uses HttpClient (not legacy HttpWebRequest) for reliable cross-platform SSL handling
            # on both Windows and Linux under .NET 6+. DangerousAcceptAnyServerCertificateValidator
            # mirrors Connect-VIServer certificate acceptance for the vCenter upload endpoint.
            $handler = [System.Net.Http.HttpClientHandler]::new()
            $handler.ServerCertificateCustomValidationCallback = `
                [System.Net.Http.HttpClientHandler]::DangerousAcceptAnyServerCertificateValidator
            $httpClient = [System.Net.Http.HttpClient]::new($handler)
            try {
                $fileStream = [System.IO.File]::OpenRead($ISOPath)
                try {
                    $content = [System.Net.Http.StreamContent]::new($fileStream)
                    $content.Headers.ContentType = `
                        [System.Net.Http.Headers.MediaTypeHeaderValue]::new('application/octet-stream')
                    $putResponse = $httpClient.PutAsync($uploadUri, $content).GetAwaiter().GetResult()
                    $putResponse.EnsureSuccessStatusCode()
                    Write-Verbose "[$($MyInvocation.MyCommand)] ISO upload complete ($([math]::Round($fileStream.Length / 1MB, 1)) MB)"
                } finally {
                    $fileStream.Dispose()
                }
            } finally {
                $httpClient.Dispose()
                $handler.Dispose()
            }

            # 5. Validate upload state before completing
            $uploadedFiles = $fileSvc.list($sessionId)
            $pending       = $uploadedFiles | Where-Object { $_.status -ne 'READY' }
            if ($pending) {
                throw "Upload validation failed — files not in READY state: $($pending.name -join ', ')"
            }

            # 6. Complete the session
            $sessionSvc.complete($sessionId)
            $sessionId = $null  # Null out — completed session does not need cleanup
            Write-Verbose "[$($MyInvocation.MyCommand)] Session completed"

            # 7. Return the new item
            $newItem = Get-ContentLibraryItem -Id $newItemId -ErrorAction Stop
            Write-Verbose "[$($MyInvocation.MyCommand)] Created '$($newItem.Name)': UID=$($newItem.Id)"
            Write-Output $newItem

        } catch {
            # Cancel orphaned session
            if ($null -ne $sessionId) {
                Write-Warning "[$($MyInvocation.MyCommand)] Cancelling orphaned session '$sessionId'"
                try { $sessionSvc.cancel($sessionId) } catch { <# suppress #> }
                try { $sessionSvc.delete($sessionId) } catch { <# suppress #> }
            }
            # Remove the incomplete empty item
            if ($null -ne $newItemId) {
                Write-Warning "[$($MyInvocation.MyCommand)] Removing incomplete item '$Name' ($newItemId)"
                try { $itemSvc.delete($newItemId) } catch {
                    Write-Warning "[$($MyInvocation.MyCommand)] Could not remove incomplete item '$newItemId': $_"
                }
            }

            $PSCmdlet.WriteError(
                [System.Management.Automation.ErrorRecord]::new(
                    $_.Exception,
                    'NewContentLibraryISOItemFailed',
                    [System.Management.Automation.ErrorCategory]::NotSpecified,
                    $ContentLibrary
                )
            )
        }
    }

    end {
        Write-Verbose "[$($MyInvocation.MyCommand)] Complete."
    }
}

