function Get-KNATGuiResultNotice {
    [CmdletBinding()]
    [OutputType([string])]
    param (
        [AllowNull()][AllowEmptyCollection()][object[]]$InputObject
    )

    $notices = New-Object 'System.Collections.Generic.List[string]'
    foreach ($item in @($InputObject)) {
        if ($null -eq $item) {
            continue
        }

        # The GUI shows a successful target result's Data rows, not the result itself, so
        # a 'SucceededWithWarnings' status would otherwise not be shown anywhere.
        $statusProperty = $item.PSObject.Properties['Status']
        if ($null -ne $statusProperty -and [string]$statusProperty.Value -match 'WithWarnings$') {
            $targetProperty = $item.PSObject.Properties['Target']
            $targetText = if ($null -ne $targetProperty -and -not [string]::IsNullOrWhiteSpace([string]$targetProperty.Value)) {
                [string]$targetProperty.Value
            }
            else {
                'the target'
            }
            $notices.Add(('The collector reported warnings for {0}; the results may be incomplete.' -f $targetText))
        }

        $candidate = $item
        $dataProperty = $item.PSObject.Properties['Data']
        if ($null -ne $dataProperty -and $null -ne $dataProperty.Value) {
            $candidate = $dataProperty.Value
        }

        $truncatedProperty = $candidate.PSObject.Properties['Truncated']
        if ($null -ne $truncatedProperty -and [bool]$truncatedProperty.Value) {
            $notices.Add('The response reached its result limit and may be truncated.')
        }

        $completeProperty = $candidate.PSObject.Properties['IsComplete']
        if ($null -ne $completeProperty -and -not [bool]$completeProperty.Value) {
            $notices.Add('The response reports incomplete directory results.')
        }

        # Health data names its warnings CollectionWarnings.
        foreach ($warningPropertyName in @('Warnings', 'CollectionWarnings')) {
            $warningProperty = $candidate.PSObject.Properties[$warningPropertyName]
            if ($null -ne $warningProperty) {
                foreach ($warning in @($warningProperty.Value)) {
                    $warningText = [string]$warning
                    if (-not [string]::IsNullOrWhiteSpace($warningText)) {
                        $notices.Add($warningText.Trim())
                    }
                }
            }
        }

        $submissionProperty = $candidate.PSObject.Properties['SubmissionState']
        if ($null -ne $submissionProperty -and [string]$submissionProperty.Value -eq 'NotSubmitted') {
            $notices.Add('The DRA handoff artifact is local only and has not been submitted.')
        }
    }

    if ($notices.Count -eq 0) {
        return $null
    }
    return [string](@($notices | Select-Object -Unique) -join ' ')
}
