param (
	[Parameter(Mandatory)]
	[string]$Tag,
	# GitHub repository in owner/name form.
	[Parameter(Mandatory)]
	[string]$Repository,
	# Directory containing the .zip files to attach to the release.
	[Parameter(Mandatory)]
	[string]$AssetDirectory
)

$ErrorActionPreference = 'Stop'
# Allow nonzero exit codes. `gh release view` if we have no release yet, which is not an error
$PSNativeCommandUseErrorActionPreference = $false

function Assert-Success($what) {
	if ($LASTEXITCODE -ne 0) { throw "$what failed with exit code $LASTEXITCODE" }
}

$files = @(Get-ChildItem -Path $AssetDirectory -Filter *.zip | ForEach-Object FullName)
if ($files.Count -eq 0) {
	throw "No .zip files found in '$AssetDirectory'"
}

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
