function Get-KNATScriptCatalog {
    <#
    .SYNOPSIS
        Lists the PowerShell scripts in a script folder, such as a folder on the share drive.

    .DESCRIPTION
        Returns one record for each .ps1 file directly in the folder (subfolders are not
        searched): Name, Path, Synopsis (from the script's comment-based help), whether the
        script has a ComputerName parameter, its size, when it changed, its SHA-256, and its
        Authenticode signature status. The scripts are parsed, never run. Files larger than
        Tools.maximumScriptSizeMB are listed with Runnable = False. With no -Path, the first
        folder in Tools.repositories is used.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Position = 0)][string]$Path,
        [AllowNull()][object]$Configuration
    )
    if ($null -eq $Configuration) { $Configuration = Get-KNATConfiguration }
    $effective = if ($null -ne $Configuration.PSObject.Properties['EffectiveConfiguration']) { $Configuration.EffectiveConfiguration } else { $Configuration }
    if ([string]::IsNullOrWhiteSpace($Path)) {
        $folders = @($effective.Tools.repositories | Where-Object { $_ -is [string] -and -not [string]::IsNullOrWhiteSpace($_) })
        if ($folders.Count -eq 0) { throw 'Choose a script folder. No folder is set in Tools.repositories.' }
        $Path = [string]$folders[0]
    }
    if (-not (Test-Path -LiteralPath $Path -PathType Container)) { throw "The script folder '$Path' was not found or cannot be opened." }
    $maximumBytes = [int64]10MB
    $limitProperty = $effective.Tools.PSObject.Properties['maximumScriptSizeMB']
    if ($null -ne $limitProperty -and [int]$limitProperty.Value -gt 0) { $maximumBytes = [int64]$limitProperty.Value * 1MB }

    $records = foreach ($file in @(Get-ChildItem -LiteralPath $Path -Filter '*.ps1' -File -ErrorAction Stop | Sort-Object Name)) {
        $synopsis = $null
        $acceptsComputerName = $false
        $parseErrorCount = 0
        $runnable = ($file.Length -le $maximumBytes)
        if ($runnable) {
            $tokens = $null; $errors = $null
            $ast = [System.Management.Automation.Language.Parser]::ParseFile($file.FullName, [ref]$tokens, [ref]$errors)
            $parseErrorCount = @($errors).Count
            $help = $ast.GetHelpContent()
            if ($null -ne $help -and -not [string]::IsNullOrWhiteSpace($help.Synopsis)) { $synopsis = $help.Synopsis.Trim() }
            if ($null -ne $ast.ParamBlock) {
                $acceptsComputerName = @($ast.ParamBlock.Parameters | Where-Object { $_.Name.VariablePath.UserPath -eq 'ComputerName' }).Count -gt 0
            }
            if ($parseErrorCount -gt 0) { $runnable = $false }
        }
        $signature = $null
        try { $signature = [string](Get-AuthenticodeSignature -LiteralPath $file.FullName -ErrorAction Stop).Status } catch { $signature = 'Unknown' }
        $record = [pscustomobject]@{
            Name                = $file.Name
            Synopsis            = $synopsis
            AcceptsComputerName = $acceptsComputerName
            Runnable            = $runnable
            ParseErrorCount     = $parseErrorCount
            SizeKB              = [math]::Round($file.Length / 1KB, 1)
            Modified            = $file.LastWriteTime
            Signature           = $signature
            Sha256              = (Get-FileHash -LiteralPath $file.FullName -Algorithm SHA256).Hash
            Path                = $file.FullName
        }
        $record.PSObject.TypeNames.Insert(0, 'KNAT.ScriptCatalogEntry')
        $record
    }
    return @($records)
}
