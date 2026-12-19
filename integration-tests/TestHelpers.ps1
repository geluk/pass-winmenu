#Requires -Version 7

# Runs an executable and waits for it to exit, capturing its output.
# Unlike `& $Path`, this also waits for GUI-subsystem executables to exit.
# It also supports passing a timeout.
function Invoke-Exe {
	param (
		[Parameter(Mandatory)] [string]$Path,
		[string[]]$Arguments = @(),
		[int]$TimeoutSeconds = 30
	)

	$startInfo = [Diagnostics.ProcessStartInfo]::new($Path)
	foreach ($argument in $Arguments) {
		$startInfo.ArgumentList.Add($argument)
	}
	$startInfo.UseShellExecute = $false
	$startInfo.RedirectStandardOutput = $true
	$startInfo.RedirectStandardError = $true

	$process = [Diagnostics.Process]::Start($startInfo)
	try {
		$stdOut = $process.StandardOutput.ReadToEndAsync()
		$stdErr = $process.StandardError.ReadToEndAsync()

		if (-not $process.WaitForExit($TimeoutSeconds * 1000)) {
			$process.Kill($true)
			throw "'$Path $Arguments' did not exit within $TimeoutSeconds seconds"
		}

		[pscustomobject]@{
			ExitCode = $process.ExitCode
			StdOut = $stdOut.Result
			StdErr = $stdErr.Result
		}
	}
	finally {
		$process.Dispose()
	}
}

# Returns the paths of all files (not directories) in a zip file, using '/' as
# the separator.
function Get-ZipFileNames {
	param (
		[Parameter(Mandatory)] [string]$ZipPath
	)

	$zip = [IO.Compression.ZipFile]::OpenRead($ZipPath)
	try {
		$zip.Entries |
			ForEach-Object { $_.FullName.Replace('\', '/') } |
			Where-Object { -not $_.EndsWith('/') }
	}
	finally {
		$zip.Dispose()
	}
}

function Get-ZipEntry {
	param (
		[Parameter(Mandatory)] [IO.Compression.ZipArchive]$Zip,
		[Parameter(Mandatory)] [string]$EntryPath
	)

	$entry = $Zip.Entries | Where-Object { $_.FullName.Replace('\', '/') -eq $EntryPath }
	if (-not $entry) {
		throw "'$EntryPath' not found in zip file"
	}
	$entry
}

# Returns the contents of a text file inside a zip file.
function Read-ZipEntryText {
	param (
		[Parameter(Mandatory)] [string]$ZipPath,
		[Parameter(Mandatory)] [string]$EntryPath
	)

	$zip = [IO.Compression.ZipFile]::OpenRead($ZipPath)
	try {
		$reader = [IO.StreamReader]::new((Get-ZipEntry $zip $EntryPath).Open())
		try {
			$reader.ReadToEnd()
		}
		finally {
			$reader.Dispose()
		}
	}
	finally {
		$zip.Dispose()
	}
}

# Extracts a single file from a zip file to the given destination path.
function Expand-ZipEntry {
	param (
		[Parameter(Mandatory)] [string]$ZipPath,
		[Parameter(Mandatory)] [string]$EntryPath,
		[Parameter(Mandatory)] [string]$Destination
	)

	$zip = [IO.Compression.ZipFile]::OpenRead($ZipPath)
	try {
		New-Item -ItemType Directory -Force (Split-Path $Destination) | Out-Null
		[IO.Compression.ZipFileExtensions]::ExtractToFile((Get-ZipEntry $zip $EntryPath), $Destination, $true)
	}
	finally {
		$zip.Dispose()
	}
}

# Replaces a setting in a configuration file, failing if it isn't present.
function Edit-Config {
	param (
		[Parameter(Mandatory)] [string]$Path,
		[Parameter(Mandatory)] [string]$Old,
		[Parameter(Mandatory)] [string]$New
	)

	$config = [IO.File]::ReadAllText($Path)
	if (-not $config.Contains($Old)) {
		throw "Could not find '$Old' in '$Path'"
	}
	[IO.File]::WriteAllText($Path, $config.Replace($Old, $New))
}

# Extracts both release packages to a temporary directory, and configures them
# to use a newly created password store and GPG key.
# Must be cleaned up with Remove-TestEnvironment.
function New-TestEnvironment {
	param (
		[Parameter(Mandatory)] [string]$ArtifactsDir
	)

	# We can't use Pester's $TestDrive, because its path may be too long for GnuPG.
	$directory = Join-Path ([IO.Path]::GetTempPath()) "pw-$([guid]::NewGuid().ToString('N').Substring(0, 6))"
	$password = 'correct horse battery staple'
	$testEnv = [pscustomobject]@{
		Directory = $directory
		GpgBin = Join-Path $directory 'pass-winmenu\lib\GnuPG\bin'
		GpgHome = Join-Path $directory 'pass-winmenu\lib\GnuPG\home'
		Store = Join-Path $directory 'store'
		Password = $password
		PasswordFile = "$password`nUsername: test-user`nurl: https://example.invalid"
		OriginalPath = $env:PATH
	}

	# GnuPG can't create its sockets if their paths are too long, but as the
	# resulting error ("can't connect to the agent") is not very helpful,
	# we will run the check ourselves.
	$longestSocket = Join-Path $testEnv.GpgHome 'S.gpg-agent.browser'
	if ($longestSocket.Length -ge 107) {
		throw "Temporary directory path is too long for GnuPG: '$longestSocket'"
	}

	try {
		Expand-Archive (Join-Path $ArtifactsDir 'pass-winmenu.zip') $directory
		Expand-Archive (Join-Path $ArtifactsDir 'pass-winmenu-nogpg.zip') (Join-Path $directory 'nogpg')

		$recipient = 'test@example.invalid'
		New-Item -ItemType Directory $testEnv.GpgHome | Out-Null
		Invoke-GnuPG $testEnv 'gpg.exe' @(
			'--batch', '--pinentry-mode', 'loopback', '--passphrase', ''
			'--quick-gen-key', "Integration Test <$recipient>", 'default', 'default', 'never'
		) | Out-Null

		New-Item -ItemType Directory (Join-Path $testEnv.Store 'web') | Out-Null
		Set-Content (Join-Path $testEnv.Store '.gpg-id') $recipient
		Set-Content (Join-Path $testEnv.Store 'web\corrupt.gpg') 'This is not a GPG file'

		Add-Password $testEnv 'web\test.gpg' $testEnv.PasswordFile

		foreach ($packageDir in 'pass-winmenu', 'nogpg\pass-winmenu') {
			Copy-Item (Join-Path $ArtifactsDir 'pw.exe') (Join-Path $directory $packageDir)
			Edit-Config (Join-Path $directory $packageDir 'pass-winmenu.yaml') `
				"location: '%userprofile%\.password-store'" `
				"location: '$($testEnv.Store)'"
		}

		# The nogpg package expects GPG in its PATH.
		$env:PATH = "$($testEnv.GpgBin);$env:PATH"
	}
	catch {
		Remove-TestEnvironment $testEnv
		throw
	}

	$testEnv
}

function Remove-TestEnvironment {
	param (
		[Parameter(Mandatory)] $TestEnv
	)

	$env:PATH = $TestEnv.OriginalPath
	if (Test-Path $TestEnv.Directory) {
		# The agent runs from the directory we're about to delete.
		Stop-GpgAgent $TestEnv
		Remove-Item -Recurse -Force $TestEnv.Directory
	}
}

# Runs a program from the bundled GnuPG, using the temporary home directory.
function Invoke-GnuPG {
	param ($TestEnv, [string]$Program, [string[]]$Arguments)

	$result = Invoke-Exe (Join-Path $TestEnv.GpgBin $Program) (@('--homedir', $TestEnv.GpgHome) + $Arguments)
	if ($result.ExitCode -ne 0) {
		throw "'$Program $Arguments' failed with exit code $($result.ExitCode): $($result.StdErr)"
	}
	$result.StdOut
}

# Encrypts a password file, and adds it to the password store.
function Add-Password {
	param (
		[Parameter(Mandatory)] $TestEnv,
		[Parameter(Mandatory)] [string]$Path,
		[Parameter(Mandatory)] [string]$Content
	)

	$plainTextPath = Join-Path $TestEnv.Directory 'plaintext.txt'
	[IO.File]::WriteAllText($plainTextPath, $Content)
	Invoke-GnuPG $TestEnv 'gpg.exe' @(
		'--batch', '--recipient', 'test@example.invalid'
		'--output', (Join-Path $TestEnv.Store $Path), '--encrypt', $plainTextPath
	) | Out-Null
	Remove-Item $plainTextPath
}

# Returns the process of the agent that uses the temporary home directory, or
# nothing if it isn't running.
function Get-GpgAgent {
	param (
		[Parameter(Mandatory)] $TestEnv
	)

	$connectAgent = Join-Path $TestEnv.GpgBin 'gpg-connect-agent.exe'
	if (-not (Test-Path $connectAgent)) {
		return
	}

	$result = Invoke-Exe $connectAgent '--homedir', $TestEnv.GpgHome, '--no-autostart', 'GETINFO pid', '/bye'
	if ($result.StdOut -match '(?m)^D (\d+)') {
		Get-Process -Id $Matches[1] -ErrorAction SilentlyContinue
	}
}

function Stop-GpgAgent {
	param (
		[Parameter(Mandatory)] $TestEnv
	)

	# If the agent disappears while GPG is using it, GPG will hang for a while,
	# so let any running instances finish first.
	$gpgPath = Join-Path $TestEnv.GpgBin 'gpg.exe'
	foreach ($gpg in Get-Process 'gpg' -ErrorAction SilentlyContinue | Where-Object Path -eq $gpgPath) {
		if (-not $gpg.WaitForExit(10000)) {
			$gpg.Kill()
			$gpg.WaitForExit()
		}
	}

	$agent = Get-GpgAgent $TestEnv
	if ($agent) {
		Invoke-GnuPG $TestEnv 'gpgconf.exe' '--kill', 'gpg-agent' | Out-Null
		if (-not $agent.WaitForExit(5000)) {
			$agent.Kill()
			$agent.WaitForExit()
		}
	}
}
