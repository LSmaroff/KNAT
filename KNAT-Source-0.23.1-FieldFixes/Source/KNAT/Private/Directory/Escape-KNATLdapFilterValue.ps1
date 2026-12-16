function Escape-KNATLdapFilterValue {
    [CmdletBinding()]
    [OutputType([string])]
    param ([AllowNull()][string]$Value)

    if ($null -eq $Value) { return '' }
    $builder = New-Object Text.StringBuilder
    foreach ($character in $Value.ToCharArray()) {
        switch ([int][char]$character) {
            0  { $null = $builder.Append('\00') }
            40 { $null = $builder.Append('\28') }
            41 { $null = $builder.Append('\29') }
            42 { $null = $builder.Append('\2a') }
            92 { $null = $builder.Append('\5c') }
            default { $null = $builder.Append($character) }
        }
    }
    return $builder.ToString()
}
