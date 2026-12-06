using System;
using System.Collections.Generic;
using System.IO.Abstractions;
using System.IO.Abstractions.TestingHelpers;
using Moq;
using PassWinmenu.WinApi;
using Shouldly;
using Xunit;

namespace PassWinmenuTests.WinApi
{
	public class ExecutablePathResolverTests
	{
		private readonly IFileSystem fileSystem;

		public ExecutablePathResolverTests()
		{
			var mockFs = new MockFileSystem(new Dictionary<string, MockFileData>
			{
				{ "C:\\file.exe", new MockFileData("") },
				{ "C:\\bin\\file.exe", new MockFileData("") }
			},
			"C:\\program");
			fileSystem = mockFs;
		}

		[Fact]
		public void Resolve_WithDirectorySeparatorChar_UsesGivenLocation()
		{
			var environment = new Mock<IEnvironment>();
			var resolver = new ExecutablePathResolver(fileSystem, environment.Object);

			var location = resolver.Resolve("C:\\file.exe");

			Assert.Equal("C:\\file.exe", location);
		}

		[Fact]
		public void Resolve_WithRelativePath_ReturnsAbsolutePath()
		{
			var environment = new Mock<IEnvironment>();
			var resolver = new ExecutablePathResolver(fileSystem, environment.Object);

			var location = resolver.Resolve("..\\file.exe");

			Assert.Equal("C:\\file.exe", location);
		}

		[Fact]
		public void Resolve_NonexistentFile_ThrowsExecutableNotFoundException()
		{
			var environment = new Mock<IEnvironment>();
			var resolver = new ExecutablePathResolver(fileSystem, environment.Object);

			Assert.Throws<ExecutableNotFoundException>(() => resolver.Resolve("C:\\non-existent-file.exe"));
		}

		[Fact]
		public void Resolve_WithoutDirectorySeparators_GetsLocationFromPath()
		{
			var environment = new Mock<IEnvironment>();
			environment.Setup(e => e.GetEnvironmentVariable("PATH")).Returns("C:\\bin");
			var resolver = new ExecutablePathResolver(fileSystem, environment.Object);

			var location = resolver.Resolve("file.exe");

			environment.Verify(e => e.GetEnvironmentVariable("PATH"), Times.Once);
			Assert.Equal("C:\\bin\\file.exe", location);
		}

		[Fact]
		public void Resolve_WithoutDirectorySeparatorsAndExtension_GetsLocationFromPath()
		{
			var environment = new Mock<IEnvironment>();
			environment.Setup(e => e.GetEnvironmentVariable("PATH")).Returns("C:\\bin");
			var resolver = new ExecutablePathResolver(fileSystem, environment.Object);

			var location = resolver.Resolve("file");

			environment.Verify(e => e.GetEnvironmentVariable("PATH"), Times.Once);
			Assert.Equal("C:\\bin\\file.exe", location);
		}

		[Fact]
		public void Resolve_NotInPath_ThrowsExecutableNotFoundException()
		{
			var environment = new Mock<IEnvironment>();
			environment.Setup(e => e.GetEnvironmentVariable("PATH")).Returns("C:\\bin");
			var resolver = new ExecutablePathResolver(fileSystem, environment.Object);

			Assert.Throws<ExecutableNotFoundException>(() => resolver.Resolve("non-existent-file"));
			environment.Verify(e => e.GetEnvironmentVariable("PATH"), Times.Once);
		}

		[Fact]
		public void Resolve_WithNullPath_ThrowsExecutableNotFoundException()
		{
			var environment = new Mock<IEnvironment>();
			environment.Setup(e => e.GetEnvironmentVariable("PATH")).Returns((string)null);
			var resolver = new ExecutablePathResolver(fileSystem, environment.Object);

			Assert.Throws<ExecutableNotFoundException>(() => resolver.Resolve("file.exe"));
			environment.Verify(e => e.GetEnvironmentVariable("PATH"), Times.Once);
		}

		[Fact]
		public void Resolve_WithEmptyPath_ThrowsExecutableNotFoundException()
		{
			var environment = new Mock<IEnvironment>();
			environment.Setup(e => e.GetEnvironmentVariable("PATH")).Returns("");
			var resolver = new ExecutablePathResolver(fileSystem, environment.Object);

			Assert.Throws<ExecutableNotFoundException>(() => resolver.Resolve("file.exe"));
		}

		[Fact]
		public void Resolve_WithInvalidPathEntries_IgnoresThem()
		{
			var environment = new Mock<IEnvironment>();
			environment.Setup(e => e.GetEnvironmentVariable("PATH"))
				.Returns(@";?;;;/bin;  ;%;'';\\invalidNetworkShare;");
			var resolver = new ExecutablePathResolver(fileSystem, environment.Object);

			var location = resolver.Resolve($"file.exe");

			Assert.Equal("C:\\bin\\file.exe", location);
		}

		[Fact]
		public void Resolve_GetFullPathFails_IgnoresEntry()
		{
			var environment = new Mock<IEnvironment>();
			environment.Setup(e => e.GetEnvironmentVariable("PATH"))
				.Returns(@"fail;/bin");
			var fileSystemMock = new Mock<IFileSystem>();
			fileSystemMock.Setup(f => f.Path.GetFullPath("/bin")).Returns("C:\\bin");
			fileSystemMock.Setup(f => f.Path.GetFullPath("fail")).Throws<Exception>();
			fileSystemMock.Setup(f => f.Path.Combine("C:\\bin", "file.exe")).Returns("C:\\bin\\file.exe");
			fileSystemMock.Setup(f => f.File.Exists(It.IsAny<string>())).Returns(true);
			var resolver = new ExecutablePathResolver(fileSystemMock.Object, environment.Object);

			var location = resolver.Resolve($"file.exe");

			Assert.Equal("C:\\bin\\file.exe", location);
		}

		[Fact]
		public void Resolve_RelativePathWithBaseDirectory_ResolvesAgainstBaseDirectory()
		{
			var fs = new MockFileSystem(new Dictionary<string, MockFileData>
			{
				{ @"C:\pass-winmenu\lib\GnuPG\bin\gpg.exe", new MockFileData("") },
				{ @"C:\elsewhere\lib\GnuPG\bin\gpg.exe", new MockFileData("") },
			},
			@"C:\elsewhere");
			var resolver = new ExecutablePathResolver(fs, new Mock<IEnvironment>().Object);

			var location = resolver.Resolve(@"lib\GnuPG\bin\gpg.exe", @"C:\pass-winmenu");

			location.ShouldBe(@"C:\pass-winmenu\lib\GnuPG\bin\gpg.exe");
		}

		[Fact]
		public void Resolve_ParentRelativePathWithBaseDirectory_ResolvesAgainstBaseDirectory()
		{
			var resolver = new ExecutablePathResolver(fileSystem, new Mock<IEnvironment>().Object);

			var location = resolver.Resolve(@"..\file.exe", @"C:\bin\sub");

			location.ShouldBe(@"C:\bin\file.exe");
		}

		[Fact]
		public void Resolve_RelativePathMissingFromBaseDirectory_IgnoresWorkingDirectory()
		{
			var fs = new MockFileSystem(new Dictionary<string, MockFileData>
			{
				{ @"C:\elsewhere\lib\gpg.exe", new MockFileData("") },
			},
			@"C:\elsewhere");
			var resolver = new ExecutablePathResolver(fs, new Mock<IEnvironment>().Object);

			Should.Throw<ExecutableNotFoundException>(() => resolver.Resolve(@"lib\gpg.exe", @"C:\pass-winmenu"));
		}

		[Fact]
		public void Resolve_AbsolutePathWithBaseDirectory_IgnoresBaseDirectory()
		{
			var resolver = new ExecutablePathResolver(fileSystem, new Mock<IEnvironment>().Object);

			var location = resolver.Resolve(@"C:\bin\file.exe", @"D:\somewhere");

			location.ShouldBe(@"C:\bin\file.exe");
		}

		[Fact]
		public void Resolve_BareNameWithBaseDirectory_GetsLocationFromPath()
		{
			var fs = new MockFileSystem(new Dictionary<string, MockFileData>
			{
				{ @"C:\bin\gpg.exe", new MockFileData("") },
				{ @"C:\pass-winmenu\gpg.exe", new MockFileData("") },
			},
			@"C:\program");
			var environment = new Mock<IEnvironment>();
			environment.Setup(e => e.GetEnvironmentVariable("PATH")).Returns(@"C:\bin");
			var resolver = new ExecutablePathResolver(fs, environment.Object);

			var location = resolver.Resolve("gpg", @"C:\pass-winmenu");

			location.ShouldBe(@"C:\bin\gpg.exe");
		}
	}
}
