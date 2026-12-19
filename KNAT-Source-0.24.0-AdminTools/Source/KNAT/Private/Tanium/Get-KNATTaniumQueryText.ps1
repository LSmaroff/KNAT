function Get-KNATTaniumQueryText {
    <#
    .SYNOPSIS
        Returns one of the constant GraphQL documents that KNAT can send to Tanium Gateway.

    .DESCRIPTION
        Every document KNAT can send is a literal in this file, keyed by name. Invoke-KNATTaniumGraphQL
        takes a name, never document text. Values are always passed in the variables object, never
        written into the text. Returns Name, Text and RootField (the data field the document asks
        for, used to tell a failed request from a partial one). -ListNames returns the names.
        Sources: Tanium Gateway User Guide 2026H2 (see Documentation\TANIUM-GATEWAY.md, section 7).
        The two KnatSchema documents are read-only introspection for the manual smoke test.
        The live-question documents bound the server-side wait with the documented source.ts
        option maxWaitTime (guide example exampleFilterDelimitedValues). The NoMaxWait variants
        are the same documents without it, for a Gateway whose schema has no maxWaitTime.
        0.24.0: the KnatEndpointSearchSensor documents read stored (TDS) endpoints with the
        reading of one sensor beside each endpoint; the caller's filter names the same sensor.
        KnatSensors lists the sensors; KnatSensorsMinimal asks for names and descriptions only,
        for a Gateway whose Sensor type lacks the other fields.
    #>
    [CmdletBinding(DefaultParameterSetName = 'Name')]
    [OutputType([pscustomobject], [string])]
    param (
        [Parameter(Mandatory, ParameterSetName = 'Name')]
        [ValidateSet(
            'KnatConnectionTest',
            'KnatEndpointByName',
            'KnatEndpointByNameWithUser',
            'KnatEndpointByNameMinimal',
            'KnatEndpointSearchSensor',
            'KnatEndpointSearchSensorWithUser',
            'KnatEndpointSearchSensorMinimal',
            'KnatSensors',
            'KnatSensorsMinimal',
            'KnatInstalledApplications',
            'KnatInstalledApplicationsFiltered',
            'KnatComputerGroups',
            'KnatComputerGroupByName',
            'KnatComputerGroupMembership',
            'KnatLiveQuestion',
            'KnatLiveQuestionRefresh',
            'KnatLiveQuestionNoMaxWait',
            'KnatLiveQuestionNoMaxWaitRefresh',
            'KnatSchemaType',
            'KnatSchemaQueryArguments'
        )]
        [string]$Name,

        [Parameter(Mandatory, ParameterSetName = 'List')]
        [switch]$ListNames
    )

    $endpointNodeFields = @'
        id
        computerID
        name
        domainName
        serialNumber
        manufacturer
        model
        chassisType
        isVirtual
        isEncrypted
        ipAddress
        macAddresses
        eidFirstSeen
        eidLastSeen
        os { name platform generation }
'@

    $liveQuestionBody = @'
    edges {
      node {
        name
        computerID
        sensorReadings(sensors: [{name: $sensorName}]) {
          columns { name values }
        }
      }
    }
    pageInfo { hasNextPage }
    collectionInfo {
      active
      success
      expectedTotal
      respondedTotal
      respondedPercentage
      startCursor
    }
  }
}
'@

    $documents = [ordered]@{
        KnatConnectionTest = @{
            RootField = 'currentUserContext'
            Text      = @'
query KnatConnectionTest {
  now
  currentUserContext {
    user { id username displayName }
    persona { id name }
  }
}
'@
        }
        KnatEndpointByName = @{
            RootField = 'endpoints'
            Text      = @"
query KnatEndpointByName(`$first: Int, `$after: Cursor, `$filter: EndpointFieldFilter) {
  endpoints(first: `$first, after: `$after, filter: `$filter) {
    totalRecords
    edges {
      node {
$endpointNodeFields
      }
    }
    pageInfo { hasNextPage endCursor }
  }
}
"@
        }
        KnatEndpointByNameWithUser = @{
            RootField = 'endpoints'
            Text      = @"
query KnatEndpointByNameWithUser(`$first: Int, `$after: Cursor, `$filter: EndpointFieldFilter) {
  endpoints(first: `$first, after: `$after, filter: `$filter) {
    totalRecords
    edges {
      node {
$endpointNodeFields
        primaryUser { email }
        lastLoggedInUser
      }
    }
    pageInfo { hasNextPage endCursor }
  }
}
"@
        }
        KnatEndpointByNameMinimal = @{
            RootField = 'endpoints'
            Text      = @'
query KnatEndpointByNameMinimal($first: Int, $after: Cursor, $filter: EndpointFieldFilter) {
  endpoints(first: $first, after: $after, filter: $filter) {
    totalRecords
    edges { node { id computerID name eidFirstSeen eidLastSeen } }
    pageInfo { hasNextPage endCursor }
  }
}
'@
        }
        KnatEndpointSearchSensor = @{
            RootField = 'endpoints'
            Text      = @"
query KnatEndpointSearchSensor(`$first: Int, `$after: Cursor, `$filter: EndpointFieldFilter, `$sensorName: String!) {
  endpoints(first: `$first, after: `$after, filter: `$filter) {
    totalRecords
    edges {
      node {
$endpointNodeFields
        sensorReadings(sensors: [{name: `$sensorName}]) {
          columns { name values }
        }
      }
    }
    pageInfo { hasNextPage endCursor }
  }
}
"@
        }
        KnatEndpointSearchSensorWithUser = @{
            RootField = 'endpoints'
            Text      = @"
query KnatEndpointSearchSensorWithUser(`$first: Int, `$after: Cursor, `$filter: EndpointFieldFilter, `$sensorName: String!) {
  endpoints(first: `$first, after: `$after, filter: `$filter) {
    totalRecords
    edges {
      node {
$endpointNodeFields
        primaryUser { email }
        lastLoggedInUser
        sensorReadings(sensors: [{name: `$sensorName}]) {
          columns { name values }
        }
      }
    }
    pageInfo { hasNextPage endCursor }
  }
}
"@
        }
        KnatEndpointSearchSensorMinimal = @{
            RootField = 'endpoints'
            Text      = @'
query KnatEndpointSearchSensorMinimal($first: Int, $after: Cursor, $filter: EndpointFieldFilter, $sensorName: String!) {
  endpoints(first: $first, after: $after, filter: $filter) {
    totalRecords
    edges {
      node {
        id
        computerID
        name
        eidFirstSeen
        eidLastSeen
        sensorReadings(sensors: [{name: $sensorName}]) {
          columns { name values }
        }
      }
    }
    pageInfo { hasNextPage endCursor }
  }
}
'@
        }
        KnatSensors = @{
            RootField = 'sensors'
            Text      = @'
query KnatSensors($first: Int, $after: Cursor) {
  sensors(first: $first, after: $after) {
    edges { node { name description category harvested hidden } }
    pageInfo { hasNextPage endCursor }
  }
}
'@
        }
        KnatSensorsMinimal = @{
            RootField = 'sensors'
            Text      = @'
query KnatSensorsMinimal($first: Int, $after: Cursor) {
  sensors(first: $first, after: $after) {
    edges { node { name description } }
    pageInfo { hasNextPage endCursor }
  }
}
'@
        }
        KnatInstalledApplications = @{
            RootField = 'endpoints'
            Text      = @'
query KnatInstalledApplications($first: Int, $filter: EndpointFieldFilter) {
  endpoints(first: $first, filter: $filter) {
    edges {
      node {
        id
        name
        installedApplications { name version uninstallable }
      }
    }
  }
}
'@
        }
        KnatInstalledApplicationsFiltered = @{
            RootField = 'endpoints'
            Text      = @'
query KnatInstalledApplicationsFiltered($first: Int, $filter: EndpointFieldFilter, $applicationName: String) {
  endpoints(first: $first, filter: $filter) {
    edges {
      node {
        id
        name
        installedApplications(filter: {path: "name", op: CONTAINS, value: $applicationName}) {
          name
          version
          uninstallable
        }
      }
    }
  }
}
'@
        }
        KnatComputerGroups = @{
            RootField = 'computerGroups'
            Text      = @'
query KnatComputerGroups($first: Int, $after: Cursor) {
  computerGroups(first: $first, after: $after) {
    edges {
      node {
        id
        name
        type
        filterEnabled
        managementRightsEnabled
        contentSet { name }
      }
    }
    pageInfo { hasNextPage endCursor }
  }
}
'@
        }
        KnatComputerGroupByName = @{
            RootField = 'computerGroup'
            Text      = @'
query KnatComputerGroupByName($name: String!) {
  computerGroup(ref: {name: $name}) {
    id
    name
    type
    filterEnabled
    managementRightsEnabled
    contentSet { name }
  }
}
'@
        }
        KnatComputerGroupMembership = @{
            RootField = 'endpoints'
            Text      = @'
query KnatComputerGroupMembership($name: String, $groupName: String) {
  endpoints(first: 1, filter: {filters: [{path: "name", value: $name}, {memberOf: {name: $groupName}}]}) {
    edges { node { id name } }
  }
}
'@
        }
        KnatLiveQuestion = @{
            RootField = 'endpoints'
            Text      = @'
query KnatLiveQuestion($first: Int, $filter: EndpointFieldFilter, $expectedCount: Int, $stableWaitTime: Int, $maxWaitTime: Int!, $sensorName: String!) {
  endpoints(
    first: $first
    filter: $filter
    source: {ts: {expectedCount: $expectedCount, stableWaitTime: $stableWaitTime, maxWaitTime: $maxWaitTime}}
  ) {
'@ + $liveQuestionBody
        }
        KnatLiveQuestionRefresh = @{
            RootField = 'endpoints'
            Text      = @'
query KnatLiveQuestionRefresh($refresh: Cursor, $first: Int, $filter: EndpointFieldFilter, $expectedCount: Int, $stableWaitTime: Int, $maxWaitTime: Int!, $sensorName: String!) {
  endpoints(
    refresh: $refresh
    first: $first
    filter: $filter
    source: {ts: {expectedCount: $expectedCount, stableWaitTime: $stableWaitTime, maxWaitTime: $maxWaitTime}}
  ) {
'@ + $liveQuestionBody
        }
        KnatLiveQuestionNoMaxWait = @{
            RootField = 'endpoints'
            Text      = @'
query KnatLiveQuestionNoMaxWait($first: Int, $filter: EndpointFieldFilter, $expectedCount: Int, $stableWaitTime: Int, $sensorName: String!) {
  endpoints(
    first: $first
    filter: $filter
    source: {ts: {expectedCount: $expectedCount, stableWaitTime: $stableWaitTime}}
  ) {
'@ + $liveQuestionBody
        }
        KnatLiveQuestionNoMaxWaitRefresh = @{
            RootField = 'endpoints'
            Text      = @'
query KnatLiveQuestionNoMaxWaitRefresh($refresh: Cursor, $first: Int, $filter: EndpointFieldFilter, $expectedCount: Int, $stableWaitTime: Int, $sensorName: String!) {
  endpoints(
    refresh: $refresh
    first: $first
    filter: $filter
    source: {ts: {expectedCount: $expectedCount, stableWaitTime: $stableWaitTime}}
  ) {
'@ + $liveQuestionBody
        }
        KnatSchemaType = @{
            RootField = 'schemaType'
            Text      = @'
query KnatSchemaType($typeName: String!) {
  schemaType: __type(name: $typeName) {
    name
    kind
    fields { name }
    inputFields { name type { name kind ofType { name kind } } }
  }
}
'@
        }
        KnatSchemaQueryArguments = @{
            RootField = 'schemaType'
            Text      = @'
query KnatSchemaQueryArguments {
  schemaType: __type(name: "Query") {
    fields {
      name
      args { name type { name kind ofType { name kind ofType { name kind } } } }
    }
  }
}
'@
        }
    }

    if ($PSCmdlet.ParameterSetName -eq 'List') {
        return @($documents.Keys)
    }

    $document = $documents[$Name]
    $result = [pscustomobject]@{
        Name      = $Name
        Text      = $document.Text
        RootField = $document.RootField
    }
    $result.PSObject.TypeNames.Insert(0, 'KNAT.Tanium.QueryText')
    return $result
}
