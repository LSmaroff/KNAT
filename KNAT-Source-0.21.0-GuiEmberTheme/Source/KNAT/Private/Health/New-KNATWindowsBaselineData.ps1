function New-KNATWindowsBaselineData {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory)][ValidateNotNullOrEmpty()][string]$ComputerName,
        [AllowNull()][object]$OperatingSystemData,
        [AllowNull()][object]$HardwareData,
        [AllowNull()][string]$OemModel,
        [AllowNull()][string]$OemManufacturer,
        [AllowEmptyCollection()][string[]]$CollectionWarnings = @()
    )

    $sourceCount = 0
    if ($null -ne $OperatingSystemData) { $sourceCount++ }
    if ($null -ne $HardwareData) { $sourceCount++ }
    if (-not [string]::IsNullOrWhiteSpace($OemModel) -or -not [string]::IsNullOrWhiteSpace($OemManufacturer)) { $sourceCount++ }
    $evidenceStatus = if ($sourceCount -eq 3) { 'Complete' } elseif ($sourceCount -gt 0) { 'Partial' } else { 'Unknown' }

    $data = [pscustomobject]@{
        SchemaVersion                       = '1.0'
        ComputerName                        = $ComputerName
        EvidenceStatus                      = $evidenceStatus
        OperatingSystemCaption              = if ($null -eq $OperatingSystemData) { $null } else { Get-KNATObjectPropertyValue -InputObject $OperatingSystemData -Name 'Caption' }
        ProductName                         = if ($null -eq $OperatingSystemData) { $null } else { Get-KNATObjectPropertyValue -InputObject $OperatingSystemData -Name 'ProductName' }
        DisplayVersion                      = if ($null -eq $OperatingSystemData) { $null } else { Get-KNATObjectPropertyValue -InputObject $OperatingSystemData -Name 'DisplayVersion' }
        Version                             = if ($null -eq $OperatingSystemData) { $null } else { Get-KNATObjectPropertyValue -InputObject $OperatingSystemData -Name 'Version' }
        FullBuild                           = if ($null -eq $OperatingSystemData) { $null } else { Get-KNATObjectPropertyValue -InputObject $OperatingSystemData -Name 'FullBuild' }
        Architecture                        = if ($null -eq $OperatingSystemData) { $null } else { Get-KNATObjectPropertyValue -InputObject $OperatingSystemData -Name 'Architecture' }
        LastBoot                            = if ($null -eq $OperatingSystemData) { $null } else { Get-KNATObjectPropertyValue -InputObject $OperatingSystemData -Name 'LastBoot' }
        Manufacturer                        = if ($null -eq $HardwareData) { $null } else { Get-KNATObjectPropertyValue -InputObject $HardwareData -Name 'Manufacturer' }
        Model                               = if ($null -eq $HardwareData) { $null } else { Get-KNATObjectPropertyValue -InputObject $HardwareData -Name 'Model' }
        SerialNumber                        = if ($null -eq $HardwareData) { $null } else { Get-KNATObjectPropertyValue -InputObject $HardwareData -Name 'SerialNumber' }
        BIOSVersion                         = if ($null -eq $HardwareData) { $null } else { Get-KNATObjectPropertyValue -InputObject $HardwareData -Name 'BIOSVersion' }
        OemManufacturer                     = if ([string]::IsNullOrWhiteSpace($OemManufacturer)) { $null } else { $OemManufacturer }
        OemModel                            = if ([string]::IsNullOrWhiteSpace($OemModel)) { $null } else { $OemModel }
        StandardDesktopConfigurationVersion = if ([string]::IsNullOrWhiteSpace($OemModel)) { $null } else { $OemModel }
        ComplianceEvaluated                 = $false
        CollectionWarnings                  = @($CollectionWarnings)
        CollectedAt                         = [datetimeoffset]::Now
    }
    $data.PSObject.TypeNames.Insert(0, 'KNAT.WindowsBaseline')
    return $data
}
