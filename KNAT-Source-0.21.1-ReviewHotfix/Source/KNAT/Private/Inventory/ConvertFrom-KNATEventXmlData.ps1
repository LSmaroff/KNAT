function ConvertFrom-KNATEventXmlData {
    [CmdletBinding()]
    [OutputType([System.Collections.IDictionary])]
    param (
        [Parameter(Mandatory)][object]$Event
    )

    $data = [ordered]@{}
    try {
        [xml]$xml = $Event.ToXml()
        $nodes = @($xml.Event.EventData.Data)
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
        return [ordered]@{}
    }
    return $data
}
