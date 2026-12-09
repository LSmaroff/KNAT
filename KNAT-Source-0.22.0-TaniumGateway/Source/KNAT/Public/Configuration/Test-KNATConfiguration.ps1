function Test-KNATConfiguration {
    <#
    .SYNOPSIS
        Validates a KNAT user-configuration override.

    .DESCRIPTION
        Parses a partial user override, which must be one JSON object, rejects
        unknown properties, merges it over the shipped defaults, and validates
        the effective configuration. An unknown property inside an Active
        Directory domain profile is reported as a warning. A relative Path is
        resolved against the current PowerShell location.
        This command does not modify configuration files.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$Path
    )

    $errors = New-Object System.Collections.Generic.List[string]
    try {
        $defaultPath = Join-Path -Path $script:KNATModuleRoot -ChildPath 'Config\default.settings.json'
        $defaults = Read-KNATJsonFile -Path $defaultPath
        $override = Read-KNATJsonFile -Path $Path -RequireObject
        $effective = Merge-KNATConfigurationData -DefaultConfiguration $defaults -OverrideConfiguration $override
        $validation = Test-KNATConfigurationData -Configuration $effective
        foreach ($message in $validation.Errors) {
            $errors.Add($message)
        }
        foreach ($message in @($validation.Warnings)) {
            Write-Warning $message
        }
    }
    catch {
        $errors.Add($_.Exception.Message)
    }

    $result = [pscustomobject]@{
        SchemaVersion = '1.0'
        Path          = $Path
        IsValid       = ($errors.Count -eq 0)
        Errors        = $errors.ToArray()
    }
    $result.PSObject.TypeNames.Insert(0, 'KNAT.ConfigurationValidation')
    return $result
}
