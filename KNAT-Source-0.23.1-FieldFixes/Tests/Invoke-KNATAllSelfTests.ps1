#Requires -Version 5.1
[CmdletBinding()]
param ()
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

& (Join-Path -Path $PSScriptRoot -ChildPath 'Invoke-KNATFoundationSelfTest.ps1')
& (Join-Path -Path $PSScriptRoot -ChildPath 'Invoke-KNATExecutionRuntimeSelfTest.ps1')
