<p align="center">
<img height="256" src="https://github.com/iina/iina/raw/master/iina/Assets.xcassets/AppIcon.appiconset/1024-1.png" />
</p>

<h1 align="center">IINA for Mavericks</h1>

<p align="center">An unofficial port of the <a href="https://github.com/iina/iina">IINA</a> video player to OS X 10.9.</p>

---

This is [IINA 1.3.0](https://github.com/iina/iina/releases/tag/v1.3.0) (May 2022), changed so that it runs on OS X 10.9 Mavericks. The original needs 10.11, and every later version needs 10.13 or newer, so 1.3.0 was the closest starting point. It isn't made or supported by the IINA team.

- [Status](#status)
- [Installing](#installing)
- [Differences from upstream](#differences-from-upstream)
- [How the port works](#how-the-port-works)
- [Building](#building)
- [Contributing](#contributing)

## Status

Experimental, but usable. On an Intel Mac with 10.9.5, opening files, playback, the on-screen controls and full screen work.

Not tested on 10.9 yet: music mode, online subtitles, web videos, video filters, the command line tool and hardware decoding. Most of these have code that was changed for the port.

## Installing

You need an Intel Mac. There is no Apple silicon version.

1. Download the zip file of the newest version from the [Releases page](https://github.com/harryfornasier/iina-mavericks/releases).
2. Unzip it.
3. The app isn't signed, so the first time, right-click it and choose **Open**.

To try changes that aren't released yet, open the newest run of the [CI workflow](https://github.com/harryfornasier/iina-mavericks/actions/workflows/ci.yml) and download `IINA-mavericks-macos-15-intel`. GitHub asks you to sign in, and deletes these builds after a while.

If something goes wrong inside the app, it shows "IINA ran into a problem" and saves the details to `~/Library/Logs/IINA-error.txt`. That file, or the crash report, shows what failed.

## Differences from upstream

### What looks or works differently

| | IINA 1.3.0 | This port on 10.9 |
| --- | --- | --- |
| Title bar | On top of the video, fades out | Always visible above the video |
| Control bar, sidebar and pop-ups | Blurred background | Plain, slightly see-through background |
| Theme | Light and dark | Light only |
| Full screen | IINA's own animation | The system's animation |
| Music mode window | No standard window buttons | Standard title bar with its buttons |
| Updates | Automatic, with Sparkle | None. "Check for Updates" opens this page |
| Web videos | youtube-dl | yt-dlp 2025.08.11, its last build for old systems |

### What is missing on 10.9

- Picture-in-picture, Touch Bar and the system's media controls
- Trackpad pinch and Force Touch gestures
- Hardware decoding of HEVC (H.265). 10.9 has no HEVC decoder, and Intel processors have one only since the 6th generation (Skylake), so the processor does the work. If 4K stutters, try **Faster decoding of 4K HEVC** under Video/Audio in Preferences, which trades picture quality for speed
- The pictures of contributors in the About window
- The "highlights" window, which opens the IINA website instead

### What is the same

Playback uses the same mpv and FFmpeg libraries that IINA 1.3.0 came with. They are from 2022, so they don't have later fixes, including security fixes. Features added to IINA after 1.3.0, such as plugins, aren't included.

## How the port works

Lowering the deployment target isn't enough, because much of what IINA uses doesn't exist on 10.9. The changes fall into four groups.

**Newer system features in IINA's code.** Calls to APIs newer than 10.9 were replaced or put behind version checks.

- `iina/Compat.swift` has replacements for things like layout constraints, fonts, colors and resolving aliases. It also handles window sizes, because IINA assumes that video reaches under the title bar.
- `iina/BackdropView.swift` takes the place of `NSVisualEffectView`.
- `iina/MavericksShims.m` sends `viewDidLoad`, `viewWillAppear` and `viewDidAppear` to IINA's view controllers, which 10.9 doesn't do, and shows errors that AppKit would hide.

**Missing symbols in the libraries.** `libmavericks.dylib`, built from `other/mavericks_compat.m`, provides the few functions and constants that the bundled libraries need and 10.9 lacks. It passes everything else on to the system. Scripts in `other/` point the libraries and the app at it.

**Swift on an old Objective-C runtime.** The runtime of 10.9 doesn't know about Swift. `libmavericks.dylib` registers Swift classes that are created while the app runs, and keeps their method tables when key-value observing makes subclasses of them. Without this the app crashes at launch, when a video opens or when the welcome window lists recent files.

**Building with a current Xcode.** It marks some of Foundation's Swift API as newer than it is, and no longer comes with a library it asks for when building for 10.9. CI works around both. The real 10.9 limits still apply, so the compiler reports code that would fail there.

CI also checks the finished app for symbols that 10.9 doesn't have, tests the runtime changes, and plays a video on a newer macOS. It can't run 10.9 itself, so changes still need a test on a real Mavericks system.

## Features

These are the features of IINA 1.3.0. See [above](#what-is-missing-on-109) for what 10.9 can't do.

* Based on [mpv](https://github.com/mpv-player/mpv), which provides the best decoding capacity on macOS
* All the features you need for video and music: subtitles, playlists, chapters…and much, much more!
* Force Touch, picture-in-picture and advanced Touch Bar support
* Customizable user interface including multiple color schemes and on screen controller (OSC) layout positioning
* Standalone Music Mode designed for audio files
* Video thumbnails
* Online subtitle searching and intelligent local subtitle matching
* Unlimited playback history
* Convenient and interactive settings for video/audio filters
* Fully customizable keyboard, mouse, trackpad, and gesture controls
* mpv configuration files and script system for advanced users
* Command line tool and browser extensions provided

## Building

Build on a Mac. First get the libraries:

```console
./other/download_libs.sh
./other/patch_libs_for_mavericks.sh
./other/download_ytdl.sh
```

Then build the `iina` scheme:

```console
xcodebuild -project iina.xcodeproj -scheme iina -configuration Release \
  -derivedDataPath build ARCHS=x86_64 ONLY_ACTIVE_ARCH=NO \
  MACOSX_DEPLOYMENT_TARGET=10.9 CODE_SIGNING_ALLOWED=NO
```

Finally, prepare the app for 10.9 and check it:

```console
./other/finish_app_for_mavericks.sh build/Build/Products/Release/IINA.app
python3 other/check_app_for_mavericks.py build/Build/Products/Release/IINA.app
```

Current versions of Xcode need two more steps before the build: `other/patch_sdk_for_mavericks.sh`, which changes the SDK inside Xcode, and an empty `libarclite_macosx.a`. `.github/workflows/ci.yml` has both and is the setup that is known to work.

The `macos-latest` job of the workflow currently fails: the newest macOS doesn't accept the way the app links to `libmavericks.dylib`. This doesn't affect 10.9, so use the build of the Intel job.

### Building mpv manually

These are the upstream instructions. Libraries built this way need the system they were built on, so they won't run on 10.9 without more work.

1. Build your own copy of mpv. If you're using a package manager to manage dependencies, the steps below outline the process.

	#### With Homebrew

	Use our tap as it passes in the correct flags to mpv's configure script:

	```console
	$ brew tap iina/homebrew-mpv-iina
	$ brew install mpv-iina
	```

	#### With MacPorts

	Pass in these flags when installing:

	```console
	# port install mpv +uchardet -bundle -rubberband configure.args="--enable-libmpv-shared --enable-lua --enable-libarchive --enable-libbluray --disable-swift --disable-rubberband"
	```

2. Copy the latest [header files from mpv](https://github.com/mpv-player/mpv/tree/master/libmpv) (\*.h) into `deps/include/mpv/`.

3. Run `other/parse_doc.rb`. This script will fetch the latest mpv documentation and generate `MPVOption.swift`, `MPVCommand.swift` and `MPVProperty.swift`. This is only needed when updating libmpv. Note that if the API changes, the player source code may also need to be changed.

4. Run `other/change_lib_dependencies.rb`. This script will deploy the dependent libraries into `deps/lib`. If you're using a package manager to manage dependencies, invoke it like so:

	#### With Homebrew
	
	```console
	$ other/change_lib_dependencies.rb "$(brew --prefix)" "$(brew --prefix mpv-iina)/lib/libmpv.dylib"
	```
	
	#### With MacPorts
	
	```console
	$ port contents mpv | grep '\.dylib$' | xargs other/change_lib_dependencies.rb /opt/local
	```

5. Open iina.xcodeproj in the [latest public version of Xcode](https://itunes.apple.com/us/app/xcode/id497799835). *IINA may not build if you use any other version.*

6. Remove all of references to .dylib files from the Frameworks group in the sidebar and drag all the .dylib files in `deps/lib` to that group.

7. Drag all the .dylib files in `deps/lib` into the "Embedded Binaries" section of the iina target.

8. Build the project.

## Contributing

Please don't report problems with this port to the IINA team. Fixes are welcome as pull requests to this repository. Say which version of OS X you tested on.

To contribute to IINA itself, or to translate it, see [the upstream project](https://github.com/iina/iina). [CONTRIBUTING.md](CONTRIBUTING.md) describes how its code is structured.

## License

IINA is licensed under the [GPLv3](LICENSE), and so is this port. All credit for the player goes to the [IINA developers](https://github.com/iina/iina/graphs/contributors).
