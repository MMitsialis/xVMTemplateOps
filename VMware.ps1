function Disconnect-vCenters {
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
        # Show the connected vCenters
        [Parameter(Mandatory = $false)]
        [switch]
        $ShowInfo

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
    }

    process {
        foreach ( $vCenter in $vCenterList) {
            $vcConnection = Connect-VIServer -Server $vCenter -Credential $MyAdminCredential

        }
    }

    end {
        $VerbosePreference = 'SilentlyContinue'
        $WarningPreference = 'Continue'
        $DebugPreference = 'SilentlyContinue'
        $vcNotConnected = $vCenterList | Where-Object { $_ -inotin $global:DefaultVIServers.Name }
        $vcNotConnected = $vcNotConnected | Sort-Object
        $vcConnected = $global:DefaultVIServers | Sort-Object -Property Name | Select-Object -Property Name, Version, User
        if ($ShowInfo) {
            Write-Host "$($global:DefaultVIServers.Count) of $($vCenterList.Count) connected"
            Write-Information "$($global:DefaultVIServers.Count) of $($vCenterList.Count) connected"
            if ( $vcNotConnected -gt 0 ) {
                Write-Host "Not connected vCenters are: `n "
                $vcNotConnected
                Write-Information "Not connected vCenters are: " $vcNotConnected
            }
            Write-Host "Connected vCenters are: "
            $vcConnected
            Write-Information "Connected vCenters are: " $vcConnected
        }
        if ($ShowInfo -eq $false -and $($vcNotConnected.Count ) -gt 0 ) {
            Write-Host "$($global:DefaultVIServers.Count) of $($vCenterList.Count) connected"
            Write-Information "$($global:DefaultVIServers.Count) of $($vCenterList.Count) connected"
            Write-Host "Not connected vCenters are: `n"
            $vcNotConnected
            Write-Information "Not connected vCenters are: " $vcNotConnected
        }
    }

 }

