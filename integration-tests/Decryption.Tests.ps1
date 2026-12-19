#Requires -Version 7

# Decrypts passwords with pw.exe, using the configuration files and the GnuPG
# installation from the release packages.

param (
	[Parameter(Mandatory)] [string]$ArtifactsDir,
	[Parameter(Mandatory)] [string]$ExpectedVersion
)

BeforeDiscovery {
	$packages = @(
		@{ Name = 'pass-winmenu.zip'; PackageDir = 'pass-winmenu' }
		@{ Name = 'pass-winmenu-nogpg.zip'; PackageDir = 'nogpg/pass-winmenu' }
	)
}

BeforeAll {
	. $PSScriptRoot/TestHelpers.ps1

	$testEnv = New-TestEnvironment $ArtifactsDir
}

AfterAll {
	if ($testEnv) {
		Remove-TestEnvironment $testEnv
	}
}

Describe 'pw.exe with <Name>' -ForEach $packages {
	BeforeAll {
		$pw = Join-Path $testEnv.Directory $PackageDir 'pw.exe'
	}

	It 'shows a password' {
		$result = Invoke-Exe $pw 'show', 'password', 'web/test'

		$result.StdErr | Should -BeNullOrEmpty
		$result.ExitCode | Should -Be 0
		$result.StdOut.TrimEnd() | Should -BeExactly $testEnv.Password
	}

	It 'shows an entire password file' {
		$result = Invoke-Exe $pw 'show', 'all', 'web/test'

		$result.StdErr | Should -BeNullOrEmpty
		$result.ExitCode | Should -Be 0
		$result.StdOut.ReplaceLineEndings("`n").TrimEnd() | Should -BeExactly $testEnv.PasswordFile
	}

	It 'shows the value of a key, ignoring case' {
		$result = Invoke-Exe $pw 'show', 'key', 'username', 'web/test'

		$result.StdErr | Should -BeNullOrEmpty
		$result.ExitCode | Should -Be 0
		$result.StdOut.TrimEnd() | Should -BeExactly 'test-user'
	}

	It 'fails if <Reason>' -ForEach @(
		@{
			Reason = 'the key does not exist'
			Arguments = 'show', 'key', 'nope', 'web/test'
			ExpectedError = 'Key does not exist'
		}
		@{
			Reason = 'the password does not exist'
			Arguments = 'show', 'password', 'web/nope'
			ExpectedError = 'Password does not exist'
		}
		@{
			Reason = 'the password file is corrupt'
			Arguments = 'show', 'password', 'web/corrupt'
			ExpectedError = 'does not look like a valid GPG file'
		}
		@{
			Reason = 'the configuration file does not exist'
			Arguments = 'show', 'password', 'web/test', '--config-file', 'nope.yaml'
			ExpectedError = 'Configuration file not found'
		}
	) {
		$result = Invoke-Exe $pw $Arguments

		$result.StdErr | Should -Match $ExpectedError
		$result.ExitCode | Should -Be 1
		$result.StdOut | Should -BeNullOrEmpty
	}
}

Describe 'pw.exe with non-ASCII passwords' {
	BeforeAll {
		$pw = Join-Path $testEnv.Directory 'pass-winmenu\pw.exe'
		Add-Password $testEnv 'web\umlaut.gpg' 'passwörd'
		Add-Password $testEnv 'web\euro.gpg' 'pw€'

		# This sets the code page of the console, which is shared with pw.exe.
		$originalEncoding = [Console]::OutputEncoding
	}

	AfterAll {
		[Console]::OutputEncoding = $originalEncoding
	}

	It 'shows <Password> using code page <CodePage>' -ForEach @(
		@{ Password = 'passwörd'; Path = 'web/umlaut'; CodePage = 850 }
		@{ Password = 'passwörd'; Path = 'web/umlaut'; CodePage = 65001 }
		@{ Password = 'pw€'; Path = 'web/euro'; CodePage = 65001 }
	) {
		[Console]::OutputEncoding = [Text.Encoding]::GetEncoding($CodePage)

		$result = Invoke-Exe $pw 'show', 'password', $Path

		$result.StdErr | Should -BeNullOrEmpty
		$result.ExitCode | Should -Be 0
		$result.StdOut.TrimEnd() | Should -BeExactly $Password
	}

	It 'fails if the password does not exist in the code page' {
		[Console]::OutputEncoding = [Text.Encoding]::GetEncoding(850)

		$result = Invoke-Exe $pw 'show', 'password', 'web/euro'

		$result.StdErr | Should -Match 'characters that do not exist in the current code page \(850\)'
		$result.ExitCode | Should -Be 1
		$result.StdOut | Should -BeNullOrEmpty
	}
}
