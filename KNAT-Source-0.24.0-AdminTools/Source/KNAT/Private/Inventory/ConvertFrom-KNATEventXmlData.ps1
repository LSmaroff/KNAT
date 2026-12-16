function ConvertFrom-KNATEventXmlData {
    [CmdletBinding()]
    [OutputType([System.Collections.IDictionary])]
    param (
        [Parameter(Mandatory)][object]$Event,
        # Optional list that receives one message for each event whose XML could not be read.
        [AllowNull()][System.Collections.Generic.List[string]]$ErrorList
    )

    $data = [ordered]@{}
    try {
        [xml]$xml = $Event.ToXml()
        # Select the XmlElements directly. Member access ($xml.Event.EventData.Data) lets the
        # PowerShell XML adapter return attribute-less <Data> elements (classic providers) as
        # plain strings, which have no GetAttribute() method.
        $nodes = @($xml.SelectNodes("/*[local-name()='Event']/*[local-name()='EventData']/*[local-name()='Data']"))
        for ($index = 0; $index -lt $nodes.Count; $index++) {
            $node = $nodes[$index]
            $name = [string]$node.GetAttribute('Name')
            if ([string]::IsNullOrWhiteSpace($name)) {
                $name = 'Value{0}' -f ($index + 1)
            }
            $value = [string]$node.InnerText
            if ($data.Contains($name)) {
                $existing = @($data[$name])
                $data[$name] = @($existing + $value)
            }
            else {
                $data[$name] = $value
            }
        }
    }
    catch {
        # The base message names the XML or event-log problem without quoting the event XML.
        if ($null -ne $ErrorList) { $ErrorList.Add([string]$_.Exception.GetBaseException().Message) }
    }
    return $data
}
