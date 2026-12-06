#nullable enable
namespace PassWinmenu.WinApi
{
	public interface IExecutablePathResolver
	{
		string Resolve(string executable);

		string Resolve(string executable, string? baseDirectory);
	}
}
