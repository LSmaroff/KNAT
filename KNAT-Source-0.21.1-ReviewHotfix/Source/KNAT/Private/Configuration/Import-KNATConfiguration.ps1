function Import-KNATConfiguration {
    [CmdletBinding()]
    param (
        [string]$DefaultConfigurationPath = (Join-Path -Path $script:KNATModuleRoot -ChildPath 'Config\default.settings.json'),
        [string]$UserConfigurationPath,
        [string]$LastValidConfigurationPath,
        [switch]$DoNotUpdateLastValid
    )

    if ([string]::IsNullOrWhiteSpace($UserConfigurationPath)) {
        $configurationRoot = Join-Path -Path (Get-KNATDataRoot) -ChildPath 'Config'
        $UserConfigurationPath = Join-Path -Path $configurationRoot -ChildPath 'knat.user.json'
    }
    if ([string]::IsNullOrWhiteSpace($LastValidConfigurationPath)) {
        $LastValidConfigurationPath = Join-Path -Path (Split-Path -Path $UserConfigurationPath -Parent) -ChildPath 'knat.last-valid.json'
    }

    $defaults = Read-KNATJsonFile -Path $DefaultConfigurationPath
    $defaultValidation = Test-KNATConfigurationData -Configuration $defaults
    if (-not $defaultValidation.IsValid) {
        throw "The shipped KNAT configuration is invalid: $($defaultValidation.Errors -join ' ')"
    }

    $effective = $defaults
    $source = 'ShippedDefault'
    $fallback = $false
    $warnings = New-Object System.Collections.Generic.List[string]

    if (Test-Path -LiteralPath $UserConfigurationPath -PathType Leaf) {
        try {
            $userOverride = Read-KNATJsonFile -Path $UserConfigurationPath
            $effective = Merge-KNATConfigurationData -DefaultConfiguration $defaults -OverrideConfiguration $userOverride
            $validation = Test-KNATConfigurationData -Configuration $effective
            if (-not $validation.IsValid) {
                throw ($validation.Errors -join ' ')
            }

            $source = 'UserOverride'
            if (-not $DoNotUpdateLastValid) {
                try {
                    Write-KNATJsonFile -Path $LastValidConfigurationPath -InputObject $userOverride
                }
                catch {
                    $warnings.Add("Valid user configuration loaded, but the last-valid copy could not be updated. $($_.Exception.Message)")
                }
            }
        }
        catch {
            $fallback = $true
            $warnings.Add("User configuration was not applied. $($_.Exception.Message)")

            if (Test-Path -LiteralPath $LastValidConfigurationPath -PathType Leaf) {
                try {
                    $lastValidOverride = Read-KNATJsonFile -Path $LastValidConfigurationPath
                    $effective = Merge-KNATConfigurationData -DefaultConfiguration $defaults -OverrideConfiguration $lastValidOverride
                    $validation = Test-KNATConfigurationData -Configuration $effective
                    if (-not $validation.IsValid) {
                        throw ($validation.Errors -join ' ')
                    }
                    $source = 'LastValid'
                }
                catch {
                    $effective = $defaults
                    $source = 'ShippedDefault'
                    $warnings.Add("Last-valid configuration was not applied. $($_.Exception.Message)")
                }
            }
            else {
                $effective = $defaults
                $source = 'ShippedDefault'
            }
        }
    }

    $result = [pscustomobject]@{
        SchemaVersion              = '1.0'
        Source                     = $source
        IsFallback                 = $fallback
        EffectiveConfiguration     = $effective
        DefaultConfigurationPath   = $DefaultConfigurationPath
        UserConfigurationPath      = $UserConfigurationPath
        LastValidConfigurationPath = $LastValidConfigurationPath
        Warnings                   = $warnings.ToArray()
        LoadedAt                   = [datetime]::Now
    }
    $result.PSObject.TypeNames.Insert(0, 'KNAT.Configuration')
    return $result
}
