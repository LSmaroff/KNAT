function Get-KNATGuiAvailability {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [string]$XamlPath = (Join-Path -Path $script:KNATModuleRoot -ChildPath 'UI\MainWindow.xaml')
    )

    $reasons = New-Object System.Collections.Generic.List[string]
    $isWindows = ([Environment]::OSVersion.Platform -eq [PlatformID]::Win32NT)

    if (-not $isWindows) {
        $reasons.Add('The KNAT WPF interface is available only on Windows.')
    }
    if ($ExecutionContext.SessionState.LanguageMode -ne 'FullLanguage') {
        $reasons.Add('The KNAT WPF interface requires FullLanguage mode.')
    }
    if (-not (Test-Path -LiteralPath $XamlPath -PathType Leaf)) {
        $reasons.Add("The KNAT main-window XAML file was not found: $XamlPath")
    }

    if ($reasons.Count -eq 0) {
        try {
            Add-Type -AssemblyName PresentationFramework -ErrorAction Stop
            Add-Type -AssemblyName PresentationCore -ErrorAction Stop
            Add-Type -AssemblyName WindowsBase -ErrorAction Stop
            [xml]$xaml = [IO.File]::ReadAllText($XamlPath)
            if ($xaml.DocumentElement.LocalName -ne 'Window') {
                throw 'The KNAT main-window XAML root element is not Window.'
            }
        }
        catch {
            $reasons.Add("WPF initialization validation failed. $($_.Exception.Message)")
        }
    }

    $isAvailable = ($reasons.Count -eq 0)
    $message = if ($isAvailable) {
        'The KNAT WPF shell and required assemblies are available.'
    }
    else {
        $reasons -join ' '
    }

    $result = [pscustomobject]@{
        SchemaVersion = '1.0'
        IsAvailable = $isAvailable
        State = if ($isAvailable) { 'Available' } else { 'Unavailable' }
        Message = $message
        XamlPath = $XamlPath
        ApartmentState = [Threading.Thread]::CurrentThread.ApartmentState.ToString()
        Reasons = @($reasons)
    }
    $result.PSObject.TypeNames.Insert(0, 'KNAT.GuiAvailability')
    return $result
}
