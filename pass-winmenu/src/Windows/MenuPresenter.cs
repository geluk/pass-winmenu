using System.Windows;

#nullable enable
namespace PassWinmenu.Windows
{
	/// <summary>
	/// Singleton class to keep track of the currently open menu. This can be
	/// used to ensure that only one menu is open at a time. Must be used only
	/// from the UI thread.
	/// </summary>
	internal class MenuPresenter
	{
		private Window? openMenu;

		/// <summary>
		/// Pushes the currently open menu to the front, if there is one.
		/// </summary>
		/// <returns>True if a menu is currently open, false otherwise.</returns>
		public bool TryActivateOpenMenu()
		{
			if (openMenu == null)
			{
				return false;
			}

			Log.Send("New window requested while one was already open; reactivating it");
			openMenu.Activate();
			return true;
		}

		/// <summary>
		/// Shows a menu, keeping track of it until it is closed.
		/// </summary>
		public void ShowDialog(Window menu)
		{
			openMenu = menu;
			try
			{
				menu.ShowDialog();
			}
			finally
			{
				openMenu = null;
			}
		}
	}
}
