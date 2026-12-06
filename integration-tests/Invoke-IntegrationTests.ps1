#Requires -Version 7

# Runs the integration tests against the packages built by build-package.ps1.
# Requires Pester 5.5 or newer.

param (
	# Directory containing the release assets.
	[string]$ArtifactsDir = (Join-Path $PSScriptRoot '..' 'artifacts'),
	# Version the executables should report, defaults to `git describe --tags`.
	[string]$ExpectedVersion
)

$ErrorActionPreference = 'Stop'

if (-not $ExpectedVersion) {
	$ExpectedVersion = git -C (Join-Path $PSScriptRoot '..') describe --tags
	if ($LASTEXITCODE -ne 0 -or -not $ExpectedVersion) {
		throw 'No expected version given, and it could not be determined with git describe'
	}
}

Import-Module Pester -MinimumVersion 5.5

$resultsDir = Join-Path $PSScriptRoot 'results'

$configuration = New-PesterConfiguration
$configuration.Run.Container = New-PesterContainer -Path $PSScriptRoot -Data @{
	ArtifactsDir = (Resolve-Path $ArtifactsDir).Path
	ExpectedVersion = $ExpectedVersion
}
$configuration.Run.PassThru = $true
$configuration.Output.Verbosity = 'Detailed'
$configuration.TestResult.Enabled = $true
$configuration.TestResult.OutputFormat = 'NUnitXml'
$configuration.TestResult.OutputPath = Join-Path $resultsDir 'integration-tests.xml'

New-Item -ItemType Directory -Force $resultsDir | Out-Null
$result = Invoke-Pester -Configuration $configuration

if ($env:GITHUB_STEP_SUMMARY) {
	$summary = @(
		'## Integration tests'
		''
		'| Passed | Failed |'
		'| --- | --- |'
		"| $($result.PassedCount) | $($result.FailedCount) |"
	)
	if ($result.Failed) {
		$summary += ''
		$summary += $result.Failed | ForEach-Object { "- :x: $($_.ExpandedPath)" }
	}
	$summary | Out-File -Append -Encoding utf8 $env:GITHUB_STEP_SUMMARY
}

if ($result.Result -ne 'Passed') {
	exit 1
}
