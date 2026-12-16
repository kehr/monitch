# Contributing

Use the issue templates for bugs, display compatibility reports, and feature requests. Read the PRD, technical design, and plan in the relevant feature directory. Use a separate branch for each feature or fix; use an isolated worktree for multi-file work and change only files needed for the goal.

After changing a Swift file, run `xcrun swift-format format --in-place <file>` and then `make lint`. Behavior and protocol changes should add tests driven by public specifications or real recorded responses in `Tests/MonitchCoreTests/`. Run `make test` and a real `make build`.

For new display-model support, record the model, firmware, connection type, raw response, state criteria, and bidirectional picture verification. Do not commit device serial numbers, personal paths, hostnames, internal network details, or complete diagnostic logs. Hardware write tests must be recoverable and must never run in CI.

Open a pull request with the provided template. Keep the change focused, describe user-visible behavior separately from implementation details, and let GitHub Actions run the shared `Check` workflow.

XcodeGen owns the project structure in `project.yml`; regenerate and commit the Xcode project after changing it. Keep shared schemes, user documentation, and compatibility boundaries synchronized with implementation. Signing identities, accounts, and private paths belong only in ignored local configuration or a secure environment.

Before committing, check for email addresses, hostnames, internal addresses, device serial numbers, complete EDID records, system logs, and temporary worktree paths. Follow the private disclosure process in [SECURITY.md](SECURITY.md) for security issues.
