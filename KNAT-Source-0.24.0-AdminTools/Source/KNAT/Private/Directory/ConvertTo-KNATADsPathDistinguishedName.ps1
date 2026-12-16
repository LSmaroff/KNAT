function ConvertTo-KNATADsPathDistinguishedName {
    [CmdletBinding()][OutputType([string])]
    param (
        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$DistinguishedName
    )

    $builder = New-Object System.Text.StringBuilder

    for ($index = 0; $index -lt $DistinguishedName.Length; $index++) {
        $character = $DistinguishedName[$index]

        if ($character -eq '/') {
            $backslashCount = 0
            for (
                $lookBehind = $index - 1
                $lookBehind -ge 0 -and $DistinguishedName[$lookBehind] -eq '\'
                $lookBehind--
            ) {
                $backslashCount++
            }

            if (($backslashCount % 2) -eq 0) {
                $null = $builder.Append('\')
            }
        }

        $null = $builder.Append($character)
    }

    return $builder.ToString()
}
