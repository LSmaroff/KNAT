function Start-KNATTaniumQuestion {
    <#
    .SYNOPSIS
        Issues a live Tanium question (endpoints run a sensor) and returns its question state.

    .DESCRIPTION
        Called by Invoke-KNATTaniumQuestion after its confirmation, and by the GUI after its own.
        1. Re-checks the gates, the target cap, the sensor allow-list and the wait limits
           (Resolve-KNATTaniumQuestionRequest), so no caller can skip them.
        2. Writes the operation record: Category TaniumLiveQuestion, StateChanging (endpoints
           run the sensor; nothing is ever changed), Status Running.
        3. Sends KnatLiveQuestion once, with -NoBusyRetry: a retry could issue a second
           question. The request carries the documented source.ts options expectedCount,
           stableWaitTime and maxWaitTime (see New-KNATTaniumQuestionVariableSet).
           If this Gateway's schema rejects maxWaitTime (a GraphQL parse or validation error
           that names it), the same question is sent once more without maxWaitTime. GraphQL
           validates a document before it runs anything (GraphQL specification, "Validation"),
           so the rejected document issued no question; this was not verified against a real
           Tanium server.
        4. Returns KNAT.Tanium.QuestionState for Wait-KNATTaniumQuestion. It holds no token,
           header or request body; the refresh cursor stays in memory only.

        A Tanium failure closes the operation Failed, records every target Failed with the note
        that the question may or may not have been issued, and is thrown. An interruption
        (Ctrl+C, GUI Cancel, an unexpected error) closes the operation Interrupted with error
        code KNAT_TANIUM_INTERRUPTED. A question that was issued cannot be cancelled by KNAT; it
        runs on the Tanium Server until it expires.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory)]
        [object]$Settings,

        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [string[]]$ComputerName,

        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string]$Sensor,

        [ValidateRange(0, 120)]
        [int]$StableWaitSeconds = 0,

        [ValidateRange(0, 600)]
        [int]$MaximumWaitSeconds = 0,

        [Parameter(Mandatory)]
        [System.Security.SecureString]$ApiToken,

        [AllowNull()]
        [System.Security.Cryptography.X509Certificates.X509Certificate2]$ClientCertificate,

        [ValidateRange(5, 300)]
        [int]$TimeoutSeconds = 60,

        # The API token came from the saved (DPAPI) file; only changes the 401 message.
        [switch]$SavedCredential,

        [AllowNull()]
        [AllowEmptyString()]
        [string]$OperationRoot
    )

    $question = Resolve-KNATTaniumQuestionRequest -Settings $Settings -ComputerName $ComputerName -Sensor $Sensor `
        -StableWaitSeconds $StableWaitSeconds -MaximumWaitSeconds $MaximumWaitSeconds
    $request = @{
        Settings        = $Settings
        ApiToken        = $ApiToken
        TimeoutSeconds  = $TimeoutSeconds
        SavedCredential = $SavedCredential
    }
    if ($null -ne $ClientCertificate) {
        $request['ClientCertificate'] = $ClientCertificate
    }

    $targets = [string[]]$question.Targets
    $context = New-KNATTaniumOperationContext -FunctionName 'Invoke-KNATTaniumQuestion' -Category 'TaniumLiveQuestion' -StateChanging `
        -TargetCount $targets.Count -OperationRoot $OperationRoot -Message 'Issuing the live Tanium question.'
    $startedAt = [datetimeoffset]::UtcNow
    $state = [pscustomobject]@{
        SchemaVersion       = '1.0'
        OperationId         = $context.OperationId
        OperationRoot       = $context.OperationRoot
        Operation           = $context
        StartedAt           = $startedAt
        Deadline            = $startedAt.AddSeconds($question.MaximumWaitSeconds)
        Targets             = $targets
        Sensor              = $question.Sensor
        StableWaitSeconds   = $question.StableWaitSeconds
        MaximumWaitSeconds  = $question.MaximumWaitSeconds
        PollIntervalSeconds = $question.PollIntervalSeconds
        UseMaxWaitTime      = $true
        StartCursor         = $null
        LastCollectionInfo  = $null
        LastNodes           = @()
        HasNextPage         = $false
        Polls               = 0
        ServerHost          = $Settings.ServerHost
        Warnings            = New-Object System.Collections.Generic.List[string]
    }
    $state.PSObject.TypeNames.Insert(0, 'KNAT.Tanium.QuestionState')

    $issueNote = 'The question may or may not have been issued; check the question history in the Tanium Console. A question that was issued runs on the Tanium Server until it expires.'
    $issued = $false
    $failure = $null
    try {
        $issue = {
            param ([bool]$UseMaxWaitTime)
            $variableSet = New-KNATTaniumQuestionVariableSet -Targets $targets -Sensor $question.Sensor `
                -StableWaitSeconds $question.StableWaitSeconds -UseMaxWaitTime $UseMaxWaitTime `
                -RemainingSeconds $question.MaximumWaitSeconds -TimeoutSeconds $TimeoutSeconds
            Invoke-KNATTaniumGraphQL @request -QueryName $variableSet.QueryName -Variables $variableSet.Variables -NoBusyRetry
        }
        try {
            $response = & $issue $true
        }
        catch {
            $graphQLCode = [string]$_.Exception.Data['GraphQLCode']
            $maxWaitRejected = ([string]$_.FullyQualifiedErrorId -eq 'KNAT_TANIUM_SCHEMA_MISMATCH') -and
                ($graphQLCode -in @('GRAPHQL_PARSE_FAILED', 'GRAPHQL_VALIDATION_FAILED', 'INVALID_GRAPHQL')) -and
                ([string]$_.Exception.Message -match 'maxWaitTime')
            if (-not $maxWaitRejected) {
                throw
            }
            $state.UseMaxWaitTime = $false
            $state.Warnings.Add('KNAT_TANIUM_MAXWAIT_UNSUPPORTED: This Tanium Gateway does not accept the maxWaitTime option, so KNAT asked the question without it. KNAT still stops waiting at MaximumWaitSeconds.')
            $response = & $issue $false
        }
        $issued = $true
        Update-KNATTaniumQuestionState -State $state -Response $response
        $null = Save-KNATProgressEvent -ProgressEvent (New-KNATProgressEvent -OperationId $context.OperationId `
                -FunctionName $context.FunctionName -Status Running -TotalCount $context.TargetCount `
                -Message 'The live Tanium question was issued. Waiting for answers.') -OperationRoot $context.OperationRoot
    }
    catch {
        $code = [string]$_.FullyQualifiedErrorId
        if ($code -notlike 'KNAT_TANIUM_*' -or $code -eq 'KNAT_TANIUM_QUERY_REFUSED') {
            throw
        }
        $failure = $_
    }
    finally {
        if (-not $issued -and $null -eq $failure -and -not $context.Finalized) {
            # Ctrl+C, a GUI Cancel or an unexpected error while the question was being issued.
            try {
                $interrupted = New-KNATTaniumFailure -Code 'KNAT_TANIUM_INTERRUPTED' -Category 'OperationFailed' -Target $Settings.ServerHost `
                    -Message ("Issuing the live Tanium question was interrupted. {0}" -f $issueNote)
                foreach ($target in $targets) {
                    $null = Add-KNATTaniumTargetResult -Context $context -Target $target -Status 'Interrupted' -Outcome 'Failed' `
                        -ErrorRecord $interrupted -Data ([pscustomobject]@{ ComputerName = $target; Sensor = $question.Sensor; QuestionIssued = 'Unknown' })
                }
            }
            catch {
                $null = $_
            }
            Complete-KNATTaniumOperation -Context $context -Status Interrupted -BestEffort `
                -Message ("Issuing the live Tanium question was interrupted. {0}" -f $issueNote)
        }
    }

    if ($null -ne $failure) {
        foreach ($target in $targets) {
            $null = Add-KNATTaniumTargetResult -Context $context -Target $target -Status 'Failed' -Outcome 'Failed' -ErrorRecord $failure `
                -Data ([pscustomobject]@{ ComputerName = $target; Sensor = $question.Sensor; QuestionIssued = 'Unknown'; Note = $issueNote })
        }
        Complete-KNATTaniumOperation -Context $context -Status Failed -Message ("The live Tanium question failed. {0}" -f $issueNote)
        foreach ($warning in $state.Warnings) {
            Write-Warning $warning
        }
        throw $failure
    }

    foreach ($warning in $state.Warnings) {
        Write-Warning $warning
    }
    return $state
}
