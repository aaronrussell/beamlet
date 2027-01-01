defmodule Beamlet.MCP.Plug do
  @moduledoc false

  # The authenticated entry to a beamlet's MCP server.
  #
  # `Beamlet.Router` mounts it at `/beamlet/mcp`, so a host that forwards to
  # that router has it:
  #
  #     forward "/", Beamlet.Router
  #
  # Every request carries one of the beamlet's own tokens as a bearer
  # credential:
  #
  #     Authorization: Bearer <token>
  #
  # The scheme is matched in any case, as HTTP has it.
  #
  # The plug turns that secret into its token, puts the
  # `Beamlet.Principal` in the conn's assigns under `:principal`, and
  # hands the request to the MCP transport, which carries the assigns
  # into the frame every server callback receives. Identity is per
  # request: nothing is remembered between one request and the next.
  #
  # The `Authorization` header goes no further than this plug. The
  # transport passes the request headers on to its session and logs
  # them when a request times out, so the secret would be logged too.
  #
  # This is where the beamlet's two OAuth roles meet the transport
  # (`Beamlet.OAuth`). A request with no token, another scheme, a secret
  # that matches no token, or an `oauth` token past its expiry is a 401
  # whose `Bearer` challenge names the protected resource metadata
  # document, which is how a chat client discovers that this beamlet is
  # its own authorization server and starts the flow. A token naming a
  # policy the beamlet does not declare, one removed from config since
  # the token was created, is a 403 with a line naming the token and
  # the policy: the credential is real but insufficient.
  #
  # The transport waits `config :beamlet, mcp: [request_timeout: ...]`
  # for a request's answer (`Beamlet.Config.mcp/0`), read per request
  # since `init/1` runs when the router compiles, before any runtime
  # config is known.

  @behaviour Plug

  import Plug.Conn

  alias Anubis.Server.Transport.StreamableHTTP
  alias Beamlet.Config
  alias Beamlet.OAuth
  alias Beamlet.Policies
  alias Beamlet.Principal
  alias Beamlet.Token
  alias Beamlet.Tokens

  @body "A beamlet token is required: Authorization: Bearer <token>"

  @impl true
  def init(_opts), do: StreamableHTTP.Plug.init(server: Beamlet.MCP.Server)

  @impl true
  def call(conn, transport_opts) do
    with {:ok, secret} <- bearer(conn),
         {:ok, token} <- Tokens.authenticate(secret),
         :ok <- declared(token) do
      conn
      |> delete_req_header("authorization")
      |> assign(:principal, Principal.from_token(token))
      |> StreamableHTTP.Plug.call(%{transport_opts | timeout: Config.mcp()[:request_timeout]})
    else
      {:error, {:no_policy, token}} -> forbidden(conn, token)
      {:error, _reason} -> unauthorized(conn)
    end
  end

  defp bearer(conn) do
    with [header] <- get_req_header(conn, "authorization"),
         [scheme, secret] <- String.split(header, " ", parts: 2),
         "bearer" <- String.downcase(scheme) do
      {:ok, secret}
    else
      _other -> {:error, :no_token}
    end
  end

  defp declared(%Token{policy: policy} = token) do
    case Policies.fetch(policy) do
      {:ok, _policy} -> :ok
      {:error, :not_found} -> {:error, {:no_policy, token}}
    end
  end

  defp unauthorized(conn) do
    challenge =
      ~s(Bearer realm="beamlet", resource_metadata="#{OAuth.resource_metadata_url()}")

    conn
    |> put_resp_header("www-authenticate", challenge)
    |> put_resp_content_type("text/plain")
    |> send_resp(401, @body)
  end

  defp forbidden(conn, token) do
    conn
    |> put_resp_content_type("text/plain")
    |> send_resp(
      403,
      "Token #{Token.label(token)} names policy #{token.policy}, " <>
        "which this beamlet does not declare."
    )
  end
end
