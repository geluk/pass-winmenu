#Requires -Version 7

# Starts pass-winmenu.exe from the release packages, and checks that it starts
# without errors.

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
	Add-Type -AssemblyName UIAutomationClient, UIAutomationTypes

	# Returns the title and text of the window shown by a process, or nothing if
	# it doesn't have a visible window.
	function Get-WindowText {
		param ([Diagnostics.Process]$Process)

		$Process.Refresh()
		if ($Process.HasExited -or $Process.MainWindowHandle -eq 0) {
			return
		}

		$window = [Windows.Automation.AutomationElement]::FromHandle($Process.MainWindowHandle)
		$isLabel = [Windows.Automation.PropertyCondition]::new(
			[Windows.Automation.AutomationElement]::ClassNameProperty, 'Static'
		)
		$text = $window.FindAll('Descendants', $isLabel) | ForEach-Object { $_.Current.Name }
		"$($window.Current.Name) $text"
	}

	# Starts pass-winmenu, and waits until it has started, exited, or shown a
	# window. Must be cleaned up with Stop-PassWinmenu.
	function Start-PassWinmenu {
		param ([string]$PackageDir, [string]$ConfigPath, [int]$TimeoutSeconds = 30)

		# The log file is created in the working directory.
		$workingDir = Join-Path $testEnv.Directory "run-$([guid]::NewGuid())"
		New-Item -ItemType Directory $workingDir | Out-Null

		$startInfo = [Diagnostics.ProcessStartInfo]::new((Join-Path $PackageDir 'pass-winmenu.exe'))
		$startInfo.ArgumentList.Add('--config-file')
		$startInfo.ArgumentList.Add($ConfigPath)
		$startInfo.WorkingDirectory = $workingDir

		$app = [pscustomobject]@{
			Process = [Diagnostics.Process]::Start($startInfo)
			LogPath = Join-Path $workingDir 'pass-winmenu.log'
			State = 'TimedOut'
			Window = $null
		}

		$stopwatch = [Diagnostics.Stopwatch]::StartNew()
		while ($stopwatch.Elapsed.TotalSeconds -lt $TimeoutSeconds) {
			if ($app.Process.HasExited) {
				$app.State = 'Exited'
				break
			}
			$app.Window = Get-WindowText $app.Process
			if ($app.Window) {
				$app.State = 'ShowedWindow'
				break
			}
			# This is logged by the last startup job.
			if ((Get-Log $app) -match 'Config reloading enabled') {
				$app.State = 'Started'
				break
			}
			Start-Sleep -Milliseconds 100
		}
		$app
	}

	function Stop-PassWinmenu {
		param ($App)

		# It has no visible windows, so we can't ask it to close.
		if (-not $App.Process.HasExited) {
			$App.Process.Kill()
			$App.Process.WaitForExit()
		}
	}

	function Get-Log {
		param ($App)

		if (Test-Path $App.LogPath) {
			Get-Content -Raw $App.LogPath
		}
	}

	# Runs Git in the password store.
	function Invoke-Git {
		git -C $testEnv.Store @args
		if ($LASTEXITCODE -ne 0) {
			throw "'git $args' failed with exit code $LASTEXITCODE"
		}
	}

	$testEnv = New-TestEnvironment $ArtifactsDir

	Invoke-Git init --quiet
	Invoke-Git add --all
	Invoke-Git -c user.name=Test -c user.email=test@example.invalid -c commit.gpgsign=false `
		commit --quiet --message 'Create password store'

	foreach ($packageDir in 'pass-winmenu', 'nogpg\pass-winmenu') {
		$configPath = Join-Path $testEnv.Directory $packageDir 'pass-winmenu.yaml'
		Edit-Config $configPath 'check-for-updates: true' 'check-for-updates: false'
		Add-Content $configPath "`ncreate-log-file: true"
	}
}

AfterAll {
	if ($testEnv) {
		Remove-TestEnvironment $testEnv
	}
}

Describe 'pass-winmenu.exe in <Name>' -ForEach $packages {
	BeforeAll {
		# Make sure that it's pass-winmenu that starts the agent.
		Stop-GpgAgent $testEnv

		$package = Join-Path $testEnv.Directory $PackageDir
		$app = Start-PassWinmenu $package (Join-Path $package 'pass-winmenu.yaml')
	}

	AfterAll {
		if ($app) {
			Stop-PassWinmenu $app
		}
	}

	It 'starts successfully' {
		$app.State | Should -Be 'Started' -Because "it should not fail with '$($app.Window)'. Log:`n$(Get-Log $app)`n"
	}

	It 'starts gpg-agent' {
		# This happens in the background, so it may take a while.
		$agent = $null
		for ($i = 0; $i -lt 20 -and -not $agent; $i++) {
			$agent = Get-GpgAgent $testEnv
			if (-not $agent) {
				Start-Sleep -Milliseconds 500
			}
		}

		$agent | Should -Not -BeNullOrEmpty
	}

	It 'enables Git support' {
		$app.Process.Refresh()
		$app.Process.Modules.ModuleName | Where-Object { $_ -like 'git2-*.dll' } | Should -Not -BeNullOrEmpty
		Get-Log $app | Should -Not -Match 'Git support will be disabled'
	}

	It 'keeps running without showing any windows' {
		$app.Process.HasExited | Should -BeFalse
		Get-WindowText $app.Process | Should -BeNullOrEmpty
	}

	It 'does not log any errors' {
		Get-Log $app | Should -Not -BeNullOrEmpty
		Get-Log $app | Should -Not -Match '\[ERR\]|unhandled exception'
	}
}

Describe 'pass-winmenu.exe with an invalid configuration file' {
	BeforeAll {
		$package = Join-Path $testEnv.Directory 'pass-winmenu'
		$configPath = Join-Path $testEnv.Directory 'invalid.yaml'
		Set-Content $configPath 'password-store: ['

		$app = Start-PassWinmenu $package $configPath
	}

	AfterAll {
		if ($app) {
			Stop-PassWinmenu $app
		}
	}

	# This also proves that the tests above are able to detect error windows.
	It 'shows an error' {
		$app.State | Should -Be 'ShowedWindow'
		$app.Window | Should -Match '^Unable to load configuration file.*YAML error'
	}
}
