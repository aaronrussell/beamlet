defmodule BeamletServer.MixProject do
  use Mix.Project

  # The server ships with the library it wraps, so it takes its version.
  @version Path.expand("../mix.exs", __DIR__)
           |> File.read!()
           |> then(&Regex.run(~r/@version "([^"]+)"/, &1, capture: :all_but_first))
           |> hd()

  def project do
    [
      app: :beamlet_server,
      version: @version,
      elixir: "~> 1.19",
      elixirc_paths: elixirc_paths(Mix.env()),
      start_permanent: Mix.env() == :prod,
      listeners: [Phoenix.CodeReloader],
      aliases: aliases(),
      deps: deps(),
      releases: releases()
    ]
  end

  # Configuration for the OTP application.
  #
  # Type `mix help compile.app` for more information.
  def application do
    [
      mod: {BeamletServer.Application, []},
      extra_applications: [:logger, :runtime_tools]
    ]
  end

  def cli do
    [
      preferred_envs: [precommit: :test, ci: :test]
    ]
  end

  # Specifies which paths to compile per environment.
  defp elixirc_paths(:test), do: ["lib", "test/support"]
  defp elixirc_paths(_), do: ["lib"]

  # Specifies your project dependencies.
  #
  # Type `mix help deps` for examples and options.
  defp deps do
    [
      {:beamlet, path: ".."},
      {:phoenix, "~> 1.8"},
      {:phoenix_live_view, "~> 1.2"},
      {:phoenix_live_reload, "~> 1.4", only: :dev},
      {:jason, "~> 1.4"},
      {:bandit, "~> 1.5"},
      {:tz, "~> 0.28"}
    ]
  end

  # Agents read module docs through print_docs, and the policy tells
  # library internals from public surface by @moduledoc false, both
  # from the Docs chunk that a release strips by default. The operator
  # config file in the data dir is merged after runtime.exs.
  defp releases do
    [
      beamlet_server: [
        include_executables_for: [:unix],
        strip_beams: [keep: ["Docs"]],
        config_providers: [
          {Beamlet.Config.Provider, path: {:system, "BEAMLET_DATA_DIR", "/config.exs"}}
        ]
      ]
    ]
  end

  # Aliases are shortcuts or tasks specific to the current project.
  # For example, to install project dependencies and perform other setup tasks, run:
  #
  #     $ mix setup
  #
  # See the documentation for `Mix` for more info on aliases.
  defp aliases do
    [
      precommit: ["compile --warnings-as-errors", "deps.unlock --unused", "format", "test"],
      # The same checks as precommit, failing where it would fix.
      ci: [
        "deps.unlock --check-unused",
        "format --check-formatted",
        "compile --warnings-as-errors",
        "test"
      ]
    ]
  end
end
