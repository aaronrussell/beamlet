# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html). Beamlet is beta until 1.0: a minor release may break things, and its entry says so.

## [Unreleased]

## [0.1.3] - 2027-01-01

### Added

- Beamlet speaks the 2026-07-28 revision of MCP. Clients that support it use it, and older clients connect as before. On the new protocol a client can run several tools at once, and a tool stops when its client disconnects.

### Changed

- Beamlet is now compatible with Ecto SQL 3.15.
- Beamlet is now compatible with pbkdf2_elixir 3.0. Existing passwords keep working.
- Dependencies are updated past their latest security advisories.

### Fixed

- A token's secret is no longer written to the log when an MCP request times out.

## [0.1.2] - 2026-12-08

### Changed

- The source has moved to Tangled: the repository now lives at [tangled.org/aaronrussell.dev/beamlet](https://tangled.org/aaronrussell.dev/beamlet). Releases continue on Hex as before.
- The Docker image has moved to Docker Hub as `docker.io/aaronrussell/beamlet`, for amd64 and arm64 as before. The GitHub Container Registry image is no longer available.

## [0.1.1] - 2026-10-09

### Added

- The Docker image has a firewall that keeps agent code off your network, opened to the hosts you choose with `BEAMLET_HTTP_ALLOW`. It needs `--cap-add NET_ADMIN`.

### Changed

- The default policy closes a few more ways for agent code to call a module indirectly, out of the policy's sight.

## [0.1.0] - 2026-10-07

First public release of Beamlet, an Elixir server that AI agents build from the inside, over MCP.

### Added

- **Run it as a server or inside your own app**
  - A standalone server, published as a Docker image, with guides for Docker and Fly.io.
  - An Elixir package you start in your own application's supervision tree.
  - The `beamlet` command line, to set up the owner, manage tokens, view policies and reset the beamlet.
- **Connect any MCP client**
  - An MCP server that clients connect to through OAuth, or with a token made on the command line.
  - A sign-in page, a home page with setup steps for each client, and a consent page.
- **Agents build in Elixir, on a running server**
  - Tools to run Elixir (`eval`), define modules (`define`) and edit them in place (`patch`), with docs agents discover as they go.
  - A database with migrations, a key/value store, PubSub, a files directory and outbound HTTP for agent code.
  - Phoenix controllers and LiveViews written by agents, mounted as routes and served live.
  - A git history of every change, recording which token made it.
- **Guardrails on every token**
  - A policy on each token setting what agent code may call: a default policy, and your own declared in a config file.
  - Limits on run time, memory and output, and outbound requests to private addresses refused.

---

[Unreleased]: https://tangled.org/aaronrussell.dev/beamlet/compare/v0.1.3...main
[0.1.3]: https://tangled.org/aaronrussell.dev/beamlet/tags/v0.1.3
[0.1.2]: https://tangled.org/aaronrussell.dev/beamlet/tags/v0.1.2
[0.1.1]: https://tangled.org/aaronrussell.dev/beamlet/tags/v0.1.1
[0.1.0]: https://tangled.org/aaronrussell.dev/beamlet/tags/v0.1.0
