using System;
using System.CommandLine;
using System.CommandLine.Builder;
using System.CommandLine.Parsing;
using System.IO;
using System.Linq;
using PInvoke;
using System.Windows;
using PassWinmenu.Configuration;
using PassWinmenu.Utilities;
using PassWinmenu.WinApi;
using PassWinmenu.Windows;

using CommandLine=System.CommandLine;

namespace PassWinmenu
{
	/// <summary>
	/// Interaction logic for App.xaml
	/// </summary>
	public sealed partial class App : Application
	{
		private const int AttachParentProcess = -1;

		private MainWindow? mainWindow;
		private IDisposable? program;
		
		private void App_Startup(object sender, StartupEventArgs e)
		{
			Current.Exit += HandleExit;
			var command = new RootCommand("View and manage passwords");

			var configFile = new CommandLine.Option<string>(
				"--config-file",
				"Path to the configuration file, relative to the main executable");
			configFile.SetDefaultValue(Path.Join(AppDomain.CurrentDomain.BaseDirectory, "pass-winmenu.yaml"));
			command.AddGlobalOption(configFile);

			command.SetHandler(HandleRun, configFile);

			var parser = new CommandLineBuilder(command).UseDefaults().Build();
			var parseResult = parser.Parse(Environment.GetCommandLineArgs()[1..]);

			if (!IsGuiRun(parseResult, configFile))
			{
				// Ensures that console output is visible when console arguments are passed.
				Kernel32.AttachConsole(AttachParentProcess);
			}

			var exitCode = parseResult.Invoke();
			// If no window was created, we're responsible for shutting down.
			if (mainWindow == null)
			{
				Shutdown(exitCode);
			}
		}

		private static bool IsGuiRun(ParseResult parseResult, params CommandLine.Option[] ownOptions)
		{
			return parseResult.Errors.Count == 0
				&& !parseResult.Directives.Any()
				&& parseResult.CommandResult.Children
					.OfType<OptionResult>()
					.All(r => ownOptions.Contains(r.Option));
		}

		private void HandleRun(string configPath)
		{
			var configManager = ConfigurationLoader.Load(new GraphicalDialogService(), configPath);

			program = configManager.Match(Program.Start, () => Disposable.Empty);

			mainWindow = new MainWindow();
		}

		private void HandleExit(object sender, ExitEventArgs e)
		{
			mainWindow?.Close();
			program?.Dispose();
			Environment.Exit(e.ApplicationExitCode);
		}

		public new static void Exit()
		{
			Current.Shutdown();
		}
	}
}
