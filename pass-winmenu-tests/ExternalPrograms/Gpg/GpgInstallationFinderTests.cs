using System.Collections.Generic;
using System.IO.Abstractions.TestingHelpers;
using Moq;
using PassWinmenu.ExternalPrograms.Gpg;
using PassWinmenu.WinApi;
using Shouldly;
using Xunit;

namespace PassWinmenuTests.ExternalPrograms.Gpg
{
	public class GpgInstallationFinderTests
	{
		[Fact]
		public void FindGpgInstallation_AbsolutePath_FindsInstallation()
		{
			var resolverMock = new Mock<IExecutablePathResolver>();
			resolverMock.Setup(r => r.Resolve(@"C:\Gpg\gpg.exe", null)).Returns(@"C:\Gpg\gpg.exe");
			var fs = new MockFileSystem();
			var finder = new GpgInstallationFinder(fs, resolverMock.Object);

			var installation = finder.FindGpgInstallation(@"C:\Gpg\gpg.exe");

			installation.ShouldSatisfyAllConditions(
				() => installation.InstallDirectory.FullName.ShouldBe(@"C:\Gpg"),
				() => installation.GpgExecutable.FullName.ShouldBe(@"C:\Gpg\gpg.exe"),
				() => installation.GpgAgentExecutable.FullName.ShouldBe(@"C:\Gpg\gpg-agent.exe"),
				() => installation.GpgConnectAgentExecutable.FullName.ShouldBe(@"C:\Gpg\gpg-connect-agent.exe")
			);
		}

		[Fact]
		public void FindGpgInstallation_EmptyPath_ReturnsDefaultLocation()
		{
			var resolverMock = new Mock<IExecutablePathResolver>();
			var fs = new MockFileSystem();
			var finder = new GpgInstallationFinder(fs, resolverMock.Object);

			var installation = finder.FindGpgInstallation();

			installation.ShouldSatisfyAllConditions(
				() => installation.InstallDirectory.FullName.ShouldBe(@"C:\Program Files (x86)\gnupg\bin"),
				() => installation.GpgExecutable.FullName.ShouldBe(@"C:\Program Files (x86)\gnupg\bin\gpg.exe"),
				() => installation.GpgAgentExecutable.FullName.ShouldBe(@"C:\Program Files (x86)\gnupg\bin\gpg-agent.exe"),
				() => installation.GpgConnectAgentExecutable.FullName.ShouldBe(@"C:\Program Files (x86)\gnupg\bin\gpg-connect-agent.exe")
			);
		}

		[Fact]
		public void FindGpgInstallation_FileNotFound_ThrowsGpgError()
		{
			var resolverMock = new Mock<IExecutablePathResolver>();
			resolverMock.Setup(r => r.Resolve(It.IsAny<string>(), It.IsAny<string>())).Throws(new ExecutableNotFoundException("Executable not found"));
			var fs = new MockFileSystem();
			var finder = new GpgInstallationFinder(fs, resolverMock.Object);

			Should.Throw<GpgError>(() => finder.FindGpgInstallation("C:\\Gpg\\gpg.exe"));
		}

		[Fact]
		public void FindGpgInstallation_NullExePath_ReturnsDefaultLocation()
		{
			var resolverMock = new Mock<IExecutablePathResolver>();
			var fs = new MockFileSystem();
			var finder = new GpgInstallationFinder(fs, resolverMock.Object);

			var installation = finder.FindGpgInstallation();

			installation.ShouldSatisfyAllConditions(
				() => installation.InstallDirectory.FullName.ShouldBe(@"C:\Program Files (x86)\gnupg\bin"),
				() => installation.GpgExecutable.FullName.ShouldBe(@"C:\Program Files (x86)\gnupg\bin\gpg.exe"),
				() => installation.GpgAgentExecutable.FullName.ShouldBe(@"C:\Program Files (x86)\gnupg\bin\gpg-agent.exe"),
				() => installation.GpgConnectAgentExecutable.FullName.ShouldBe(@"C:\Program Files (x86)\gnupg\bin\gpg-connect-agent.exe")
			);
		}

		[Fact]
		public void FindGpgInstallation_RelativePath_PassesBaseDirectoryToResolver()
		{
			var resolverMock = new Mock<IExecutablePathResolver>();
			resolverMock.Setup(r => r.Resolve(@"lib\GnuPG\bin\gpg.exe", @"C:\pass-winmenu"))
				.Returns(@"C:\pass-winmenu\lib\GnuPG\bin\gpg.exe");
			var fs = new MockFileSystem();
			var finder = new GpgInstallationFinder(fs, resolverMock.Object);

			var installation = finder.FindGpgInstallation(@"lib\GnuPG\bin\gpg.exe", @"C:\pass-winmenu");

			installation.ShouldSatisfyAllConditions(
				() => installation.InstallDirectory.FullName.ShouldBe(@"C:\pass-winmenu\lib\GnuPG\bin"),
				() => installation.GpgExecutable.FullName.ShouldBe(@"C:\pass-winmenu\lib\GnuPG\bin\gpg.exe"),
				() => installation.GpgAgentExecutable.FullName.ShouldBe(@"C:\pass-winmenu\lib\GnuPG\bin\gpg-agent.exe")
			);
		}
	}
}
