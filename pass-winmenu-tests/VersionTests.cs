using Shouldly;
using Xunit;

namespace PassWinmenuTests
{
	public class VersionTests
	{
		[Fact]
		public void Version_IsSet()
		{
			var version = PassWinmenu.Program.Version;

			version.ShouldNotBeNullOrWhiteSpace();
			version.ShouldNotBe("1.0.0"); // This is the SDK default
		}
	}
}
