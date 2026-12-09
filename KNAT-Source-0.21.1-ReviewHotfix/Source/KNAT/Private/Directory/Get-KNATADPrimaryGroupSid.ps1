function Get-KNATADPrimaryGroupSid {
    [CmdletBinding()]
    [OutputType([string])]
    param (
        [Parameter(Mandatory)][object]$ObjectSid,
        [Parameter(Mandatory)][uint32]$PrimaryGroupId
    )

    $accountSid = ConvertTo-KNATADSIdString -Value $ObjectSid
    $separatorIndex = $accountSid.LastIndexOf('-')
    if ($separatorIndex -le 1 -or $separatorIndex -ge ($accountSid.Length - 1)) {
        throw "The account SID '$accountSid' does not contain a replaceable RID."
    }
    return $accountSid.Substring(0, $separatorIndex) + '-' + [string]$PrimaryGroupId
}
