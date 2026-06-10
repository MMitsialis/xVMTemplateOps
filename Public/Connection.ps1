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

function Initialize-PowerCLIModules {
<#
.SYNOPSIS
    Ensures required VMware PowerCLI modules are loaded in the current session.

.DESCRIPTION
    Checks whether VMware.VimAutomation.Core and VMware.VimAutomation.Cis.Core are
    present and imports them if not. Safe to call repeatedly — already-loaded modules
    are not re-imported.

    Called automatically by all Content Library orchestrator functions. Can also be
    invoked manually before using the pipeline-oriented core functions directly.

    Module purposes:
      VMware.VimAutomation.Core     — VM, Content Library, and vCenter connection cmdlets
      VMware.VimAutomation.Cis.Core — CIS REST endpoint access required for ISO uploads

.EXAMPLE
    Initialize-PowerCLIModules

    Loads both modules if they are not already in the session. Produces no output on
    success; throws a descriptive error if a module cannot be found.

.EXAMPLE
    Initialize-PowerCLIModules -Verbose

    Emits a verbose message for each module showing whether it was loaded or already present.

.NOTES
    NAME:       Initialize-PowerCLIModules
    AUTHOR:     Marc Mitsialis
    EMAIL:      marc.mitsialis@gmail.com
    LASTEDIT:   2026-04-13
    VERSION:    1.0.0
    REQUIRES:   VMware PowerCLI 12.0 or later
    CHANGELOG:
        1.0.0 (2026-04-13) - Initial release
#>
    [CmdletBinding()]
    param()

    $required = @(
        'VMware.VimAutomation.Core',
        'VMware.VimAutomation.Cis.Core'
    )

    foreach ($moduleName in $required) {
        if (Get-Module -Name $moduleName) {
            Write-Verbose "[$($MyInvocation.MyCommand)] '$moduleName' already loaded — skipping"
            continue
        }

        Write-Verbose "[$($MyInvocation.MyCommand)] Loading '$moduleName'"
        try {
            Import-Module -Name $moduleName -ErrorAction Stop
            Write-Verbose "[$($MyInvocation.MyCommand)] '$moduleName' loaded successfully"
        } catch {
            throw ("Required module '$moduleName' could not be loaded: $($_.Exception.Message)`n" +
                   "Install VMware PowerCLI 12.0 or later with: Install-Module -Name VMware.PowerCLI")
        }
    }
}

function Connect-ContentLibraryVIServer {
<#
.SYNOPSIS
    Establishes an authenticated vCenter session for Content Library operations.

.DESCRIPTION
    Wraps Connect-VIServer using Get-MyAdminCredential (alias: myac) for credential
    retrieval. Validates that the resulting session includes CIS endpoint access,
    which is required by the ISO upload functions.

    Supports connecting to multiple vCenter servers in a single call. Returns the
    resulting VIServer connection object(s) to the pipeline.

    If a session to the specified server already exists and CIS is accessible, the
    session is reused. If the existing session lacks CIS (established before
    VMware.VimAutomation.Cis.Core was loaded), it is disconnected and a fresh
    CIS-enabled session is created automatically.

    If -Credential is supplied it is used directly; Get-MyAdminCredential is not called.

.PARAMETER VCenterServer
    FQDN or IP address of the vCenter server(s) to connect to.
    Accepts multiple values and pipeline input.

.PARAMETER Credential
    PSCredential to use for authentication. When supplied, Get-MyAdminCredential
    is not called. Useful when a credential object is already in scope.

.PARAMETER CredentialLabel
    Optional label passed to Get-MyAdminCredential to select a stored credential
    set. Ignored when -Credential is supplied.

.EXAMPLE
    Connect-ContentLibraryVIServer -VCenterServer 'vcenter01.domain.local'

.EXAMPLE
    Connect-ContentLibraryVIServer -VCenterServer 'vcenter01.domain.local' -Credential $MyAdminCredential

.EXAMPLE
    Connect-ContentLibraryVIServer -VCenterServer 'vcenter01.domain.local', 'vcenter02.domain.local'

.EXAMPLE
    'vcenter01.domain.local' | Connect-ContentLibraryVIServer -CredentialLabel 'prod-admin'

.NOTES
    NAME:       Connect-ContentLibraryVIServer
    AUTHOR:     Marc Mitsialis
    EMAIL:      marc.mitsialis@gmail.com
    LASTEDIT:   2026-04-14
    VERSION:    1.2.1
    REQUIRES:   VMware PowerCLI 12.0 or later
                Get-MyAdminCredential (alias: myac) loaded in session (unless -Credential is supplied)
    CHANGELOG:
        1.2.1 (2026-04-14) - BUGFIX: Explicitly call Connect-CisServer after Connect-VIServer —
                              Connect-VIServer auto-connects CIS only when Cis.Core was loaded
                              before the first Connect-VIServer call in the session; explicit call
                              ensures CIS is available regardless of module load order.
                              Wrap Get-CisService probe in try/catch — it throws a terminating
                              error (not non-terminating) when no CIS session exists, so
                              -ErrorAction SilentlyContinue was insufficient.
        1.2.0 (2026-04-14) - Added -Credential parameter: accepts a PSCredential directly,
                              bypassing Get-MyAdminCredential
        1.1.1 (2026-04-14) - BUGFIX: When an existing VI session is detected but CIS endpoint is
                              unavailable (session was established before Cis.Core module loaded),
                              disconnect and reconnect to obtain a CIS-enabled session instead of
                              reusing the broken connection
        1.1.0 (2026-04-13) - Added: calls Initialize-PowerCLIModules at start of begin block to auto-load required PowerCLI modules
        1.0.0 (2026-04-13) - Initial release
#>
    [CmdletBinding()]
    [OutputType('VMware.VimAutomation.ViCore.Types.V1.VIServer')]
    param(
        [Parameter(Mandatory, ValueFromPipeline, ValueFromPipelineByPropertyName)]
        [ValidateNotNullOrEmpty()]
        [string[]]$VCenterServer,

        [Parameter()]
        [System.Management.Automation.PSCredential]
        [System.Management.Automation.Credential()]
        $Credential,

        [Parameter()]
        [string]$CredentialLabel
    )

    begin {
        Initialize-PowerCLIModules

        # Use supplied credential directly, or retrieve via Get-MyAdminCredential
        if ($PSBoundParameters.ContainsKey('Credential')) {
            $credential = $Credential
            Write-Verbose "[$($MyInvocation.MyCommand)] Using supplied -Credential"
        } else {
            Write-Verbose "[$($MyInvocation.MyCommand)] Retrieving admin credential via Get-MyAdminCredential"
            try {
                $credParams = @{}
                if ($PSBoundParameters.ContainsKey('CredentialLabel')) {
                    $credParams['Label'] = $CredentialLabel
                }
                # Get-MyAdminCredential (alias: myac) is expected to return a [PSCredential]
                $credential = Get-MyAdminCredential @credParams -ErrorAction Stop
            } catch {
                throw "Failed to retrieve admin credential via Get-MyAdminCredential: $_"
            }
        }
    }

    process {
        foreach ($server in $VCenterServer) {

            # Reuse existing session only if CIS endpoint is also available.
            # CIS is unavailable when Connect-VIServer was called before VMware.VimAutomation.Cis.Core
            # was imported — the VI session exists but was established without CIS support.
            $existingSession = $global:DefaultVIServers |
                Where-Object { $_.Name -eq $server -and $_.IsConnected }
            if ($existingSession) {
                # Get-CisService throws a terminating error when no CIS session exists —
                # try/catch is required; -ErrorAction SilentlyContinue is insufficient here.
                $cisTest = $null
                try { $cisTest = Get-CisService -Name 'com.vmware.content.library.item' -ErrorAction Stop } catch {}
                if ($cisTest) {
                    Write-Warning "[$($MyInvocation.MyCommand)] Already connected to '$server' — reusing existing session"
                    Write-Output $existingSession
                    continue
                }
                # CIS not accessible on the existing session — disconnect and fall through to reconnect.
                # This happens when Connect-VIServer was called before Cis.Core was loaded.
                Write-Verbose "[$($MyInvocation.MyCommand)] Existing session to '$server' has no CIS endpoint — disconnecting to reconnect with CIS support"
                Disconnect-VIServer -Server $existingSession -Confirm:$false -ErrorAction SilentlyContinue
            }

            Write-Verbose "[$($MyInvocation.MyCommand)] Connecting to '$server'"
            try {
                $session = Connect-VIServer -Server $server -Credential $credential -ErrorAction Stop
                Write-Verbose "[$($MyInvocation.MyCommand)] Connected (VI): $($session.Name) — User: $($session.User)"

                # Explicitly connect CIS endpoint — Connect-VIServer auto-connects CIS only when
                # Cis.Core was loaded before the first Connect-VIServer call in this session.
                # Calling Connect-CisServer explicitly ensures reliability regardless of load order.
                try {
                    Connect-CisServer -Server $server -Credential $credential -ErrorAction Stop | Out-Null
                    Write-Verbose "[$($MyInvocation.MyCommand)] Connected (CIS): $server"
                } catch {
                    Write-Warning "[$($MyInvocation.MyCommand)] CIS endpoint not available on '$server'. ISO/OVA upload functions will not work. Verify vCenter 7.0+ and PowerCLI 12.0+."
                }

                Write-Output $session

            } catch {
                $PSCmdlet.WriteError(
                    [System.Management.Automation.ErrorRecord]::new(
                        $_.Exception,
                        'ConnectVIServerFailed',
                        [System.Management.Automation.ErrorCategory]::ConnectionError,
                        $server
                    )
                )
            }
        }
    }

    end {
        Write-Verbose "[$($MyInvocation.MyCommand)] Connection phase complete. Active sessions: $($global:DefaultVIServers.Count)"
    }
}

