param (
	[Parameter(Mandatory)]
	[string]$Tag,
	# GitHub repository in owner/name form.
	[Parameter(Mandatory)]
	[string]$Repository,
	# Files to attach to the release.
	[Parameter(Mandatory)]
	[string[]]$Assets
)

$ErrorActionPreference = 'Stop'
# Allow nonzero exit codes. `gh release view` if we have no release yet, which is not an error
$PSNativeCommandUseErrorActionPreference = $false

function Assert-Success($what) {
	if ($LASTEXITCODE -ne 0) { throw "$what failed with exit code $LASTEXITCODE" }
}

$missing = @($Assets | Where-Object { -not (Test-Path -PathType Leaf $_) })
if ($missing.Count -gt 0) {
	throw "Release files not found: $($missing -join ', ')"
}
$files = @($Assets | ForEach-Object { (Resolve-Path $_).Path })

$prerelease = if ($Tag.Contains('-')) { 'true' } else { 'false' }

gh release view $Tag --repo $Repository *> $null
if ($LASTEXITCODE -eq 0) {
	gh release upload $Tag @files --repo $Repository --clobber
	Assert-Success 'Uploading the release files'
	gh release edit $Tag --repo $Repository "--prerelease=$prerelease"
	Assert-Success 'Updating the release'
}
else {
	gh release create $Tag @files --repo $Repository --draft "--prerelease=$prerelease" --title $Tag
	Assert-Success 'Creating the release'
}
