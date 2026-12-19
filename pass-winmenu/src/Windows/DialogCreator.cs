using System;
using System.Collections.Generic;
using System.Linq;
using System.Windows;
using PassWinmenu.Configuration;
using PassWinmenu.PasswordManagement;
using PassWinmenu.Utilities;

#nullable enable
namespace PassWinmenu.Windows
{
	internal class DialogCreator
	{
		private readonly IPasswordManager passwordManager;
		private readonly PathDisplayService pathDisplayService;
		private readonly MenuPresenter menuPresenter;
		private readonly InterfaceConfig config;

		public DialogCreator(
			IPasswordManager passwordManager,
			PathDisplayService pathDisplayService,
			MenuPresenter menuPresenter,
			InterfaceConfig config)
		{
			this.passwordManager = passwordManager;
			this.pathDisplayService = pathDisplayService;
			this.menuPresenter = menuPresenter;
			this.config = config;
		}

		/// <summary>
		/// Opens a window where the user can choose the location for a new password file.
		/// </summary>
		/// <returns>
		/// The path to the file that the user has chosen, or null if the user didn't choose
		/// anything, or if another menu was already open.
		/// </returns>
		public string? ShowFileSelectionWindow()
		{
			if (menuPresenter.TryActivateOpenMenu())
			{
				return null;
			}

			// Ask the user where the password file should be placed.
			var pathWindow = new FileSelectionWindow(passwordManager.PasswordStore, config, "Choose a location...");
			menuPresenter.ShowDialog(pathWindow);
			if (!pathWindow.Success)
			{
				return null;
			}
			return pathWindow.SelectionText + Program.EncryptedFileExtension;
		}

		/// <summary>
		/// Asks the user to choose a password file.
		/// </summary>
		/// <returns>
		/// The path to the chosen password file (relative to the password directory),
		/// or null if the user didn't choose anything, or if another menu was already open.
		/// </returns>
		public PasswordFile? RequestPasswordFile()
		{
			Helpers.AssertOnUiThread();

			if (menuPresenter.TryActivateOpenMenu())
			{
				return null;
			}

			// Find GPG-encrypted password files
			var passFiles = passwordManager.GetPasswordFiles().ToList();
			if (passFiles.Count == 0)
			{
				MessageBox.Show("Your password store doesn't appear to contain any passwords yet.", "Empty password store", MessageBoxButton.OK, MessageBoxImage.Information);
				return null;
			}
			return ShowPasswordMenu(passFiles, pathDisplayService.GetDisplayPath, "Select a password...").ValueOrDefault();
		}



		/// <summary>
		/// Opens the password menu and displays it to the user, allowing them to choose an existing password file.
		/// </summary>
		/// <param name="options">A list of options the user can choose from.</param>
		/// <param name="keySelector">A function that selects a string to display for each option in <paramref name="options"/>.</param>
		/// <param name="hint">A search hint to show, or null if no hint should be shown.</param>
		/// <returns>One of the values contained in <paramref name="options"/>, or none if no option was chosen, or if another menu was already open.</returns>
		public Option<TEntry> ShowPasswordMenu<TEntry>(IEnumerable<TEntry> options, Func<TEntry, string> keySelector, string hint)
		{
			if (menuPresenter.TryActivateOpenMenu())
			{
				return default;
			}

			var menu = new PasswordSelectionWindow<TEntry>(options, keySelector, config, hint);
			menuPresenter.ShowDialog(menu);
			if (menu.Success)
			{
				return Option.Some(menu.Selection);
			}

			return default;
		}

	}
}
