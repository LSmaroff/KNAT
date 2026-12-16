function Wait-KNATTaniumQuestion {
    <#
    .SYNOPSIS
        Waits for the answers to a live Tanium question and records the results.

    .DESCRIPTION
        Polls with KnatLiveQuestionRefresh (refresh = the newest collectionInfo.startCursor, so
        Gateway re-reads the same collection instead of starting a new one) until:
        - collectionInfo.success is true (the collection is complete), or
        - collectionInfo.active is false (the collection ended), or
        - KNAT's deadline (StartedAt + MaximumWaitSeconds) passed. The number of polls is also
          capped at MaximumWaitSeconds / PollIntervalSeconds, so a slow server cannot stretch
          the wait. KNAT's deadline is the safety net behind the server-side maxWaitTime.
        Sleeps PollIntervalSeconds between polls, never past the deadline. Busy (503) retries are
        allowed on refreshes. Stop-KNATOperation is checked before each poll.

        Then writes one target result per input name (StateChanging, Changed = $false):
        Responded (succeeded), NoResponse (counted TimedOut when the deadline passed, else
        Failed) or Cancelled, and closes the operation Completed, CompletedWithErrors or
        Cancelled. A responding endpoint matches an input name when its name equals the input
        (case-insensitive) or starts with "<input>."; an input matched by several endpoints gets
        one row per endpoint; an answer that matches no input is ignored with a warning. A Tanium
        error while polling ends the wait: the answers received so far are returned with a
        warning.

        Stopping the wait (Stop-KNATOperation, Ctrl+C, GUI Cancel) records the unanswered targets
        Cancelled and the operation Cancelled with the note that the question continues on the
        Tanium Server until it expires. Returns KNAT.Tanium.QuestionResult rows.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory)]
        [object]$State,

        [Parameter(Mandatory)]
        [object]$Settings,

        [Parameter(Mandatory)]
        [System.Security.SecureString]$ApiToken,

        [AllowNull()]
        [System.Security.Cryptography.X509Certificates.X509Certificate2]$ClientCertificate,

        [ValidateRange(5, 300)]
        [int]$TimeoutSeconds = 60,

        # The API token came from the saved (DPAPI) file; only changes the 401 message.
        [switch]$SavedCredential
    )

    if ($null -eq $State.PSObject.Properties['Operation'] -or $State.PSObject.TypeNames -notcontains 'KNAT.Tanium.QuestionState') {
        throw 'State must be the question state returned by Start-KNATTaniumQuestion.'
    }
    $context = $State.Operation
    if ($context.Finalized) {
        throw "The live Tanium question $($State.OperationId) was already recorded as $($context.Status)."
    }
    $request = @{
        Settings        = $Settings
        ApiToken        = $ApiToken
        TimeoutSeconds  = $TimeoutSeconds
        SavedCredential = $SavedCredential
    }
    if ($null -ne $ClientCertificate) {
        $request['ClientCertificate'] = $ClientCertificate
    }

    $stopNote = 'Waiting stopped. The question was issued and continues on the Tanium Server until it expires.'
    $firstWarning = $State.Warnings.Count
    $targets = [string[]]$State.Targets
    $recorded = New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::OrdinalIgnoreCase)
    $results = New-Object System.Collections.Generic.List[object]
    $maximumPolls = [int][Math]::Ceiling($State.MaximumWaitSeconds / [double]$State.PollIntervalSeconds)
    $stopRequested = $false
    $pollFailure = $null
    $unexpected = $false
    $readFlag = {
        param ([string]$Path)
        $value = Get-KNATTaniumJsonValue -InputObject $State.LastCollectionInfo -Path $Path
        return ($value -is [bool] -and $value)
    }

    try {
        while (-not (& $readFlag 'success') -and (& $readFlag 'active') -and $State.Polls -lt $maximumPolls) {
            if ([string]::IsNullOrEmpty($State.StartCursor)) {
                $State.Warnings.Add('KNAT_TANIUM_NO_CURSOR: Tanium Gateway returned no collection cursor, so KNAT cannot wait for more answers.')
                break
            }
            $remaining = ($State.Deadline - [datetimeoffset]::UtcNow).TotalSeconds
            if ($remaining -le 0) {
                break
            }
            if (Test-KNATCancellationRequested -OperationId $context.OperationId -OperationRoot $context.OperationRoot) {
                $stopRequested = $true
                break
            }
            Start-Sleep -Seconds ([int][Math]::Max(1, [Math]::Min([double]$State.PollIntervalSeconds, [Math]::Ceiling($remaining))))
            $remaining = ($State.Deadline - [datetimeoffset]::UtcNow).TotalSeconds
            if ($remaining -le 0) {
                break
            }

            $variableSet = New-KNATTaniumQuestionVariableSet -Targets $targets -Sensor $State.Sensor `
                -StableWaitSeconds $State.StableWaitSeconds -UseMaxWaitTime $State.UseMaxWaitTime `
                -RemainingSeconds ([int][Math]::Ceiling($remaining)) -TimeoutSeconds $TimeoutSeconds -Refresh $State.StartCursor
            try {
                $response = Invoke-KNATTaniumGraphQL @request -QueryName $variableSet.QueryName -Variables $variableSet.Variables
            }
            catch {
                $code = [string]$_.FullyQualifiedErrorId
                if ($code -notlike 'KNAT_TANIUM_*' -or $code -eq 'KNAT_TANIUM_QUERY_REFUSED') {
                    throw
                }
                $pollFailure = $_
                $State.Warnings.Add(("{0}: {1} KNAT stopped waiting; the answers received so far are returned. The question continues on the Tanium Server until it expires." -f $code, $_.Exception.Message))
                break
            }
            $State.Polls++
            Update-KNATTaniumQuestionState -State $State -Response $response
            $responded = Get-KNATTaniumJsonValue -InputObject $State.LastCollectionInfo -Path 'respondedTotal'
            $expected = Get-KNATTaniumJsonValue -InputObject $State.LastCollectionInfo -Path 'expectedTotal'
            $percentage = Get-KNATTaniumJsonValue -InputObject $State.LastCollectionInfo -Path 'respondedPercentage'
            $null = Save-KNATProgressEvent -ProgressEvent (New-KNATProgressEvent -OperationId $context.OperationId `
                    -FunctionName $context.FunctionName -Status Running -TotalCount $context.TargetCount `
                    -Message ("Waiting for answers: {0} responded of {1} expected ({2}%)." -f $responded, $expected, $percentage)) `
                -OperationRoot $context.OperationRoot
        }

        $success = & $readFlag 'success'
        $active = & $readFlag 'active'
        $timedOut = (-not $success) -and $active -and -not $stopRequested -and $null -eq $pollFailure -and
            -not [string]::IsNullOrEmpty($State.StartCursor)
        if ($timedOut) {
            $State.Warnings.Add(("KNAT_TANIUM_QUESTION_TIMEOUT: The collection did not complete within {0} seconds (MaximumWaitSeconds). Endpoints that did not answer are reported as NoResponse; the question continues on the Tanium Server until it expires." -f $State.MaximumWaitSeconds))
        }
        if ($State.HasNextPage) {
            $State.Warnings.Add('KNAT_TANIUM_TRUNCATED: More endpoints answered than fit in one page of 100; KNAT read only the first page.')
        }
        if ($stopRequested) {
            $State.Warnings.Add($stopNote)
        }

        # Match each answering endpoint to the input names it stands for.
        $matchedNodes = @{}
        foreach ($target in $targets) {
            $matchedNodes[$target] = New-Object System.Collections.Generic.List[object]
        }
        foreach ($node in @($State.LastNodes)) {
            $nodeName = [string](Get-KNATTaniumJsonValue -InputObject $node -Path 'name')
            $matchedAny = $false
            foreach ($target in $targets) {
                if ([string]::Equals($nodeName, $target, [StringComparison]::OrdinalIgnoreCase) -or
                    $nodeName.StartsWith($target + '.', [StringComparison]::OrdinalIgnoreCase)) {
                    $matchedNodes[$target].Add($node)
                    $matchedAny = $true
                }
            }
            if (-not $matchedAny) {
                $State.Warnings.Add(("KNAT_TANIUM_UNMATCHED_ANSWER: The endpoint '{0}' answered but matches no requested name; its answer was ignored." -f $nodeName))
            }
        }

        $retrievedAt = [datetimeoffset]::UtcNow
        $rowParameters = @{
            OperationId    = $context.OperationId
            Sensor         = $State.Sensor
            CollectionInfo = $State.LastCollectionInfo
            TimedOut       = $timedOut
            ServerHost     = $State.ServerHost
            RetrievedAt    = $retrievedAt
        }
        foreach ($target in $targets) {
            $nodes = $matchedNodes[$target].ToArray()
            if ($nodes.Count -gt 0) {
                $rows = @(foreach ($node in $nodes) { ConvertTo-KNATTaniumQuestionResult @rowParameters -InputName $target -Status 'Responded' -Node $node })
                $null = Add-KNATTaniumTargetResult -Context $context -Target $target -Status 'Responded' -Outcome 'Succeeded' -Data $rows
            }
            elseif ($stopRequested) {
                $rows = @(ConvertTo-KNATTaniumQuestionResult @rowParameters -InputName $target -Status 'Cancelled')
                $null = Add-KNATTaniumTargetResult -Context $context -Target $target -Status 'Cancelled' -Outcome 'Cancelled' -Data $rows -CancellationRequested
            }
            else {
                $rows = @(ConvertTo-KNATTaniumQuestionResult @rowParameters -InputName $target -Status 'NoResponse')
                $outcome = if ($timedOut) { 'TimedOut' } else { 'Failed' }
                $null = Add-KNATTaniumTargetResult -Context $context -Target $target -Status 'NoResponse' -Outcome $outcome -Data $rows -ErrorRecord $pollFailure
            }
            $null = $recorded.Add($target)
            foreach ($row in $rows) {
                $results.Add($row)
            }
        }

        if ($stopRequested) {
            Complete-KNATTaniumOperation -Context $context -Status Cancelled -Message $stopNote
        }
        else {
            $finalStatus = if (($context.FailedCount + $context.TimedOutCount) -gt 0) { 'CompletedWithErrors' } else { 'Completed' }
            Complete-KNATTaniumOperation -Context $context -Status $finalStatus -Message 'The live Tanium question completed.'
        }
    }
    catch {
        if ($_.Exception -isnot [System.Management.Automation.PipelineStoppedException]) {
            $unexpected = $true
        }
        throw
    }
    finally {
        if (-not $context.Finalized) {
            # Ctrl+C or a GUI Cancel (a pipeline stop, which may skip catch blocks) or an
            # unexpected error ended the wait. Every target without a result is recorded
            # Cancelled; each write is best effort so the stop or error still reaches the caller.
            try {
                foreach ($target in $targets) {
                    if ($recorded.Contains($target)) {
                        continue
                    }
                    $cancelledRow = ConvertTo-KNATTaniumQuestionResult -OperationId $context.OperationId -InputName $target -Status 'Cancelled' `
                        -Sensor $State.Sensor -CollectionInfo $State.LastCollectionInfo -ServerHost $State.ServerHost -RetrievedAt ([datetimeoffset]::UtcNow)
                    $null = Add-KNATTaniumTargetResult -Context $context -Target $target -Status 'Cancelled' -Outcome 'Cancelled' `
                        -Data @($cancelledRow) -CancellationRequested
                    $null = $recorded.Add($target)
                }
            }
            catch {
                $null = $_
            }
            $finalStatus = if ($unexpected) { 'Interrupted' } else { 'Cancelled' }
            Complete-KNATTaniumOperation -Context $context -Status $finalStatus -BestEffort -Message $stopNote
        }
    }

    for ($index = $firstWarning; $index -lt $State.Warnings.Count; $index++) {
        Write-Warning $State.Warnings[$index]
    }
    return $results.ToArray()
}
