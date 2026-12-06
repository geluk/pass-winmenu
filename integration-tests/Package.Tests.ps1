#Requires -Version 7

# Checks the release packages produced by build-package.ps1, without running
# GPG or opening any windows.

param (
	[Parameter(Mandatory)] [string]$ArtifactsDir,
	[Parameter(Mandatory)] [string]$ExpectedVersion
)

BeforeDiscovery {
	$zips = @(
		@{
			Name = 'pass-winmenu.zip'
			GpgPath = "gpg-path: 'lib\GnuPG\bin\gpg.exe'"
			GpgFiles = 'gpg.exe', 'gpgconf.exe', 'gpg-agent.exe', 'gpgconf.ctl'
		}
		@{
			Name = 'pass-winmenu-nogpg.zip'
			GpgPath = "gpg-path: 'gpg'"
			GpgFiles = @()
		}
	)

	$executables = @(
		@{ Name = 'pw.exe'; Zip = $null; Label = 'pw.exe' }
		@{ Name = 'pass-winmenu.exe'; Zip = 'pass-winmenu.zip'; Label = 'pass-winmenu.exe in pass-winmenu.zip' }
		@{ Name = 'pass-winmenu.exe'; Zip = 'pass-winmenu-nogpg.zip'; Label = 'pass-winmenu.exe in pass-winmenu-nogpg.zip' }
	)
}

BeforeAll {
	. $PSScriptRoot/TestHelpers.ps1
}

Describe 'Release assets' {
	It '<_> is present' -ForEach 'pass-winmenu.zip', 'pass-winmenu-nogpg.zip', 'pw.exe' {
		Join-Path $ArtifactsDir $_ | Should -Exist
	}
}

Describe '<Name>' -ForEach $zips {
	BeforeAll {
		$zipPath = Join-Path $ArtifactsDir $Name
		$files = @(Get-ZipFileNames $zipPath)
	}

	It 'has everything in a single pass-winmenu folder' {
		$files | Where-Object { -not $_.StartsWith('pass-winmenu/') } | Should -BeNullOrEmpty
	}

	It 'contains only pass-winmenu.exe and pass-winmenu.yaml outside lib/' {
		$files |
			Where-Object { -not $_.StartsWith('pass-winmenu/lib/') } |
			Sort-Object |
			Should -Be 'pass-winmenu/pass-winmenu.exe', 'pass-winmenu/pass-winmenu.yaml'
	}

	It 'contains the expected GnuPG files' {
		$libFiles = $files | Where-Object { $_.StartsWith('pass-winmenu/lib/') }
		if ($GpgFiles) {
			foreach ($file in $GpgFiles) {
				$libFiles | Should -Contain "pass-winmenu/lib/GnuPG/bin/$file"
			}
		}
		else {
			$libFiles | Should -BeNullOrEmpty
		}
	}

	It 'has a configuration file with <GpgPath>' {
		$config = Read-ZipEntryText $zipPath 'pass-winmenu/pass-winmenu.yaml'
		$config | Should -Match "(?m)^\s*$([regex]::Escape($GpgPath))\s*$"
		$config | Should -Not -Match '(?m)^\s*gpg-path: null\s*$'
	}
}

Describe 'Version of <Label>' -ForEach $executables {
	BeforeAll {
		if ($Zip) {
			$exePath = Join-Path $TestDrive $Zip $Name
			Expand-ZipEntry (Join-Path $ArtifactsDir $Zip) "pass-winmenu/$Name" $exePath
		}
		else {
			$exePath = Join-Path $ArtifactsDir $Name
		}

		# Same as Directory.Build.targets: the first number in `git describe`,
		# padded to four parts for the file version.
		$numericVersion = [regex]::Match($ExpectedVersion, '\d+(\.\d+)*').Value
		$parts = [Collections.Generic.List[string]]$numericVersion.Split('.')
		while ($parts.Count -lt 4) { $parts.Add('0') }
		$expectedFileVersion = $parts -join '.'
	}

	It 'prints the expected version with --version' {
		$result = Invoke-Exe $exePath '--version'

		$result.ExitCode | Should -Be 0 -Because "stderr was: $($result.StdErr)"
		$result.StdOut.Trim() | Should -Be $ExpectedVersion
	}

	It 'has the expected product version' {
		(Get-Item $exePath).VersionInfo.ProductVersion | Should -Be $ExpectedVersion
	}

	It 'has the expected file version' {
		(Get-Item $exePath).VersionInfo.FileVersion | Should -Be $expectedFileVersion
	}
}
