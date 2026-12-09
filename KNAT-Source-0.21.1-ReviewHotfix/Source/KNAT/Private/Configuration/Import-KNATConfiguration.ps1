function Import-KNATConfiguration {
    [CmdletBinding()]
    param (
        [string]$DefaultConfigurationPath = (Join-Path -Path $script:KNATModuleRoot -ChildPath 'Config\default.settings.json'),
        [string]$UserConfigurationPath,
        [string]$LastValidConfigurationPath,
        [switch]$DoNotUpdateLastValid
    )

    # Relative paths are resolved once, against the PowerShell location, so Test-Path, the reads,
    # and the last-valid write below all use the same files.
    if ([string]::IsNullOrWhiteSpace($UserConfigurationPath)) {
        $configurationRoot = Join-Path -Path (Get-KNATDataRoot) -ChildPath 'Config'
        $UserConfigurationPath = Join-Path -Path $configurationRoot -ChildPath 'knat.user.json'
    }
    else {
        $UserConfigurationPath = Resolve-KNATFileSystemPath -Path $UserConfigurationPath
    }
    if ([string]::IsNullOrWhiteSpace($LastValidConfigurationPath)) {
        $LastValidConfigurationPath = Join-Path -Path (Split-Path -Path $UserConfigurationPath -Parent) -ChildPath 'knat.last-valid.json'
    }
    else {
        $LastValidConfigurationPath = Resolve-KNATFileSystemPath -Path $LastValidConfigurationPath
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
            $userOverride = Read-KNATJsonFile -Path $UserConfigurationPath -RequireObject
            $effective = Merge-KNATConfigurationData -DefaultConfiguration $defaults -OverrideConfiguration $userOverride
            $validation = Test-KNATConfigurationData -Configuration $effective
            if (-not $validation.IsValid) {
                throw ($validation.Errors -join ' ')
            }

            $source = 'UserOverride'
            foreach ($validationWarning in @($validation.Warnings)) {
                $warnings.Add("User configuration: $validationWarning")
            }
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
                    $lastValidOverride = Read-KNATJsonFile -Path $LastValidConfigurationPath -RequireObject
                    $effective = Merge-KNATConfigurationData -DefaultConfiguration $defaults -OverrideConfiguration $lastValidOverride
                    $validation = Test-KNATConfigurationData -Configuration $effective
                    if (-not $validation.IsValid) {
                        throw ($validation.Errors -join ' ')
                    }

                    # Fail closed: while the user configuration is invalid, the DRA gates keep their
                    # shipped values. A gate opened in the last-valid copy is not reopened by a file
                    # that no longer loads; the operator has to correct the user configuration.
                    $resetGates = New-Object System.Collections.Generic.List[string]
                    foreach ($gate in @('enabled', 'allowInstallPrompt', 'allowGroupMove')) {
                        $shippedValue = [bool]$defaults['DRA'][$gate]
                        if ([bool]$effective['DRA'][$gate] -ne $shippedValue) {
                            $effective['DRA'][$gate] = $shippedValue
                            $resetGates.Add("DRA.$gate")
                        }
                    }
                    if ($resetGates.Count -gt 0) {
                        $warnings.Add("The user configuration is invalid, so $($resetGates.ToArray() -join ', ') kept the shipped values instead of the last-valid copy. Correct the user configuration to change them.")
                    }

                    $source = 'LastValid'
                    foreach ($validationWarning in @($validation.Warnings)) {
                        $warnings.Add("Last-valid configuration: $validationWarning")
                    }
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
