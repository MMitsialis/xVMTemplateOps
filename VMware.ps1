function Disconnect-vCenters {
    [CmdletBinding()]
    param (
        # List of vCenters to disconnect
        [Parameter(ValueFromPipeline=$true, ValueFromPipelineByPropertyName=$true)]
        [string[]]$vCenters
    )

    begin {
        if ( $global:vcenterList ) {
            $Vcenters = $global:vcenterList
        }
    }

    process {
        foreach ( $viserver in $global:DefaultVIServers) { Disconnect-VIServer -Server $viserver -Confirm:$false }
    }

    end {
        Write-Host "vCenters disconnected! "
        $global:DefaultVIServers  | Format-Table
    }
}

function Connect-vCenters {
    [CmdletBinding()]
    param (
        [Parameter(ValueFromPipeline=$true, ValueFromPipelineByPropertyName=$true)]
        [string[]]$vCenters,
        [Parameter(ValueFromPipeline=$true, ValueFromPipelineByPropertyName=$true)]
        [pscredential]$credential
    )

    begin {
        if ( $global:vcenterList -and $null -eq $vCenters  ) {
            $Vcenters = $global:vcenterList
        }
    # }
    #     if ( $global:vcenterList ) {
    #         $Vcenters = $global:vcenterList
    #     }

        if ( $Global:MyAdminCredential) {
            $credential = $Global:MyAdminCredential
        }

    }

    process {
        Foreach ( $Vcenter in $Vcenters) {
            Connect-Viserver -Server $vCenter -Credential $credential -ErrorAction SilentlyContinue
        }

    }

    end {
        Write-Host "vCenters Connected! "
        $global:DefaultVIServers  | Format-Table
    }
}

