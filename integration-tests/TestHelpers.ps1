#Requires -Version 7

# Runs an executable and waits for it to exit, capturing its output.
# Unlike `& $Path`, this also waits for GUI-subsystem executables such as
# pass-winmenu.exe, and doesn't hang forever if the process never exits.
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
		# Read both streams asynchronously, so a full buffer can't block the process.
		$stdOut = $process.StandardOutput.ReadToEndAsync()
		$stdErr = $process.StandardError.ReadToEndAsync()

		if (-not $process.WaitForExit($TimeoutSeconds * 1000)) {
			$process.Kill($true)
			throw "'$Path $Arguments' did not exit within $TimeoutSeconds seconds"
		}
		# Waits for the output streams to be fully read.
		$process.WaitForExit()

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
