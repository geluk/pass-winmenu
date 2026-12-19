using System.CommandLine;

namespace PassWinmenu.CommandLine;

public class Program
{
	private static int Main(string[] args)
	{
		return CommandBuilder.Build().Invoke(args);
	}
}
