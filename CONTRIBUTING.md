# Contributing to FineTune Neo

Thank you for your interest in contributing to FineTune Neo!

## Building from Source

1. Clone the repository:
   ```bash
   git clone https://github.com/adschfr/FineTune-Neo.git
   cd FineTune-Neo
   ```

2. Build, install and launch:
   ```bash
   ./scripts/install-neo.sh
   ```
   This needs Xcode. It builds a Release and installs it as `/Applications/FineTune Neo.app`. [FORK.md](FORK.md) explains signing.

3. Run the unit tests:
   ```bash
   ./scripts/test.sh
   ```
   A test run does not create taps, request permissions or touch the installed app.

To run a Debug build from Xcode instead, set your own signing under Signing & Capabilities and quit the installed app first. Both would process the same apps and use the same settings file.

## Submitting Issues

- Check existing issues before creating a new one
- Include macOS version and steps to reproduce
- For audio issues, include which apps were playing audio

## Pull Requests

Small fixes are welcome as pull requests. For larger features or a series of dependent pull requests, please open an issue first so we can discuss the scope before you start.

I maintain Neo on my own, so please keep it to one or two open pull requests at a time.

1. Fork the repository
2. Create a feature branch (`git checkout -b feature/my-feature`)
3. Make your changes
4. Test with multiple audio sources and output devices
5. Commit your changes
6. Push to your fork and open a pull request

### AI-assisted contributions

I use AI tools to develop FineTune Neo, and you're welcome to use them too. Please mention in your pull request whether you used AI tools and what they helped with.

Whatever tools you use, please explain what your change does, why it's useful and how you tested it. If there's anything you couldn't test yourself, please mention that too.

## Code Style

- Follow existing patterns in the codebase
- Use `@Observable` and `@MainActor` for state management
- Audio callback code must be real-time safe (no allocations, locks, or ObjC)
- Views: props first, callbacks for mutations, `@State` only for local UI state

## Audio Callback Guidelines

Code running in `processAudioCallback()` must be real-time safe:

- No memory allocations (`malloc`, `new`, `Array.append`)
- No locks (`NSLock`, `DispatchSemaphore`, `os_unfair_lock`)
- No Objective-C messaging
- No file I/O or logging
- No Swift `print()` statements

## Testing

Before submitting:
- Run `./scripts/test.sh`
- Test with 2+ output devices
- Test device hot-plug (disconnect during playback)
- Test with 5+ apps playing audio simultaneously
