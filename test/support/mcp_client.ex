defmodule Beamlet.MCPClient do
  @moduledoc """
  A minimal MCP client for tests: JSON-RPC through `Beamlet.MCP.Plug`
  with `Plug.Test`, no endpoint.

  `initialize/1` takes a token, does the handshake and returns a
  client carrying the session id and the secret, since every request
  sends both. `rpc/3` with `nil` sends neither, for tests of the
  unauthenticated path.

  `stateless/1` returns a client of the 2026-07-28 protocol instead,
  which has no handshake and no session: each request names its
  version and method in headers and carries its metadata in `_meta`.
  """

  import ExUnit.Assertions
  import Plug.Conn
  import Plug.Test

  alias Beamlet.Token

  defstruct [:session_id, :secret, stateless: false]

  @typedoc "A client: the secret it authenticates with, and its session unless it is stateless."
  @type t :: %__MODULE__{
          session_id: String.t() | nil,
          secret: String.t() | nil,
          stateless: boolean()
        }

  @plug_opts Beamlet.MCP.Plug.init([])
  @session_header "mcp-session-id"
  @protocol_version "2025-06-18"
  @stateless_version "2026-07-28"

  @doc "Initializes a session with the token's secret; returns the client and the initialize result."
  @spec initialize(Token.t()) :: {t(), map()}
  def initialize(%Token{secret: secret}) when is_binary(secret) do
    conn =
      rpc(%__MODULE__{secret: secret}, "initialize", %{
        protocolVersion: @protocol_version,
        capabilities: %{},
        clientInfo: %{name: "test", version: "0"}
      })

    [session_id] = get_resp_header(conn, @session_header)
    result = result(conn)
    client = %__MODULE__{session_id: session_id, secret: secret}
    assert notify(client, "notifications/initialized").status == 202
    {client, result}
  end

  @doc "A client of the stateless protocol, authenticating with the token's secret."
  @spec stateless(Token.t()) :: t()
  def stateless(%Token{secret: secret}) when is_binary(secret) do
    %__MODULE__{secret: secret, stateless: true}
  end

  @doc "Lists the server's tools."
  @spec list_tools(t()) :: [map()]
  def list_tools(%__MODULE__{} = client) do
    %{"tools" => tools} = client |> rpc("tools/list", %{}) |> result()
    tools
  end

  @doc "Calls a tool; returns the tool result."
  @spec call_tool(t(), String.t(), map()) :: map()
  def call_tool(%__MODULE__{} = client, name, arguments) do
    client |> rpc("tools/call", %{name: name, arguments: arguments}) |> result()
  end

  @doc "Sends one JSON-RPC request and returns the conn. `id:` sets the request id, for a test that cancels it."
  @spec rpc(t() | nil, String.t(), map(), keyword()) :: Plug.Conn.t()
  def rpc(client, method, params, opts \\ []) do
    id = Keyword.get_lazy(opts, :id, fn -> System.unique_integer([:positive]) end)
    post(client, %{jsonrpc: "2.0", id: id, method: method, params: params})
  end

  @doc "Sends one JSON-RPC notification and returns the conn."
  @spec notify(t(), String.t(), map()) :: Plug.Conn.t()
  def notify(client, method, params \\ %{}) do
    post(client, %{jsonrpc: "2.0", method: method, params: params})
  end

  defp post(%__MODULE__{stateless: true} = client, body) do
    body = put_in(body, [:params, :_meta], stateless_meta())

    conn(:post, "/", JSON.encode!(body))
    |> put_req_header("content-type", "application/json")
    |> put_req_header("accept", "application/json, text/event-stream")
    |> put_req_header("mcp-protocol-version", @stateless_version)
    |> put_req_header("mcp-method", body.method)
    |> put_optional_header("mcp-name", body.params[:name])
    |> put_client_headers(client)
    |> Beamlet.MCP.Plug.call(@plug_opts)
  end

  defp post(client, body) do
    conn(:post, "/", JSON.encode!(body))
    |> put_req_header("content-type", "application/json")
    |> put_req_header("accept", "application/json")
    |> put_client_headers(client)
    |> Beamlet.MCP.Plug.call(@plug_opts)
  end

  defp stateless_meta do
    %{
      "io.modelcontextprotocol/protocolVersion" => @stateless_version,
      "io.modelcontextprotocol/clientCapabilities" => %{},
      "io.modelcontextprotocol/clientInfo" => %{name: "test", version: "0"}
    }
  end

  defp put_client_headers(conn, nil), do: conn

  defp put_client_headers(conn, %__MODULE__{session_id: session_id, secret: secret}) do
    conn
    |> put_optional_header(@session_header, session_id)
    |> put_optional_header("authorization", secret && "Bearer #{secret}")
  end

  defp put_optional_header(conn, _name, nil), do: conn
  defp put_optional_header(conn, name, value), do: put_req_header(conn, name, value)

  defp result(conn) do
    assert conn.status == 200, "expected 200, got #{conn.status}: #{conn.resp_body}"
    assert %{"result" => result} = JSON.decode!(conn.resp_body)
    result
  end
end
