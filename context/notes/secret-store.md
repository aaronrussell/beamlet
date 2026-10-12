# The secret store

**Status:** Shaped, not yet planned (2026-10-12). Roadmap, Next, 0.2.0. The planning pass pins the names, the sentinel format and the CLI shapes; this note records the design and what was weighed.

Credentials agent code never holds. The owner stores a key bound to the hosts it belongs to, agent code names it, and `Host.HTTP` puts the value into the request on its way out. Agent code can also store what it receives, a token from an OAuth flow it built, and from then on sees only the name. Nothing ever returns a value: the store is `Host.KV` with no `get`.

## What it defends

A credential in an agent's hands can be seen, used and kept. Today, in a table or `__kv`, all three are open to every token and to the model's context. The store closes *seen* and *kept* for an honest agent and for low-effort prompt injection, the two likeliest ways in (`security.md` § 8): the value never passes through a model, never lands where a model reads, and an injected "post this to evil.com with the GitHub key" sends a placeholder that is substituted only for the key's own hosts. *Used* stays open by definition. Injected code can still call GitHub with the GitHub key, bounded by what the key itself may do, so the guide says to give a fine-grained, read-only key where one exists.

Against code past the policy it closes nothing, and the design accepts that. The policy is a guardrail, not containment (`security.md` § 1): an escape reads `beamlet.db` and its own process memory, so an in-process store cannot keep a value from it. The shape that could, the store in another OS process or container under another uid, was weighed and left for later: it turns *kept* into *used* under escape, so a `beamlet reset` would end the exposure without rotating third-party keys, but it costs a second process in the image, a TLS-terminating performer since an HTTPS request cannot be rewritten by a CONNECT proxy, a supervisor, a second uid for the CLI, and gives an embedder nothing. The isolation boundary the roadmap already names, agent code on a node of its own, makes the beamlet node the secret holder for free. So the one constraint the store takes from that future is that resolution happens inside the request performer, never in agent-visible code, so the performer can move across that boundary later. A separate container, environment variables alone and an external secrets manager were weighed too: the first gains only against a kernel bug, the second protects nothing a row does not under escape and encodes the host binding badly, the third is out of character and its reader token is itself a secret.

## Where secrets live

Rows in the beamlet's database, as design § Two databases already placed them: a durable record Beamlet acts on, whoever created it. `Beamlet.Secrets` owns `Beamlet.Secret`: a name, the value, the bound hosts, and the provenance of who stored it, the same struct a route row carries. The name follows the token name rule and is one namespace across the beamlet, prefixed by domain as `Host.KV` asks (`gmail:42:access`). Values are stored as they are: a hash cannot be substituted, and encrypting with a key that sits in the same data dir buys nothing against the reader the stance concedes. Encrypting at rest with `SECRET_KEY_BASE` when the environment sets it, so a backup of the volume carries ciphertext, is a possible later refinement, not part of this.

Two sources, recorded on the row. An **owner** secret comes from the CLI, `beamlet secrets.set NAME --host HOST`, repeatable for several hosts, the value read from a prompt or piped input, never argv, so it stays out of shell history and process listings; `secrets` lists names, hosts and sources, `secrets.update` changes the hosts, `secrets.delete` removes one. The CLI boots the system half, as the token commands do. An **agent** secret comes from `Host.Secrets.put/3` under a principal. Agent code may create, replace and delete its own, never read any, and never touch an owner's; the refusal says to ask the owner. Agent secrets are part of what agents built, Beamlet's record of agent work in the beamlet's database exactly like route rows, so `beamlet reset` deletes them and keeps the owner's.

The admin page is a second surface for owner secrets when the admin UI lands, and nothing here precludes it.

## How agent code names one

`Host.Secrets.ref/1` takes a name and returns a placeholder string, raising a teaching error when no secret has that name, which is one indexed read. Agent code puts the placeholder wherever the API wants the credential:

```elixir
Host.HTTP.get(url, auth: {:bearer, Host.Secrets.ref("github")})
Host.HTTP.post(token_url, form: [code: code, client_secret: Host.Secrets.ref("google-client-secret")])
```

Placeholders were chosen over an explicit `secret:` option and over implicit attachment by host, because where a credential goes varies by API, a bearer header, basic auth, a query parameter, a `client_secret` in a token exchange body, and the model reading the API docs knows that where the owner should not have to. `Host.Secrets.print_secrets/0` lists names, hosts and sources for discovery, never values. A model typing the placeholder by hand gains nothing, since substitution is host-bound and no value comes back, so the format is plain and documented.

The placeholder is made of unreserved characters only, letters, digits, hyphen and underscore, so it comes through Req's encoders unchanged: `params:` and `form:` URL-encode, `json:` escapes nothing in it. The exact format is for the planning pass.

## Substitution

`Host.HTTP` wraps the adapter. The wrapper takes the request as the steps built it, substitutes every placeholder in the URL, the headers and the body, runs `Req.Finch` on the result, and hands back the response paired with the *original* request. Inside the adapter and not in a request step, because Req gives agent code the request struct after the steps run in two places, the `into` function's accumulator and the `retry` function, and either would show a substituted header. Swapping the original back in the adapter's result, and in the accumulator the `into` function sees, closes both. A `Req.Response` carries no request, and `Host.Router.call/4` never goes through HTTP, so nothing exposes the value afterwards; the one echo is the bound host returning what it received, which is the owner's chosen host.

The rules at substitution:

- **The host must be bound.** The wrapper runs per hop, as the outbound guard does, so a redirect to another host meets the check again; Req strips `authorization` on a cross-host redirect but not a custom header or a query parameter. A placeholder whose secret is not bound to this hop's host refuses the request with a teaching error naming the host refused and the hosts bound, and pointing at `secrets.update` for an owner's secret or a `put` with the right host for an agent's own. Refusing rather than sending the literal, because the literal is harmless and refusing teaches.
- **Over https only**, or http to a host in the private allow list. A placeholder sent in the clear to a public host is the leak the binding exists to stop.
- **Basic auth is unwrapped.** `auth: {:basic, ref}` reaches the adapter as `Basic <base64>`, so the wrapper decodes that header, substitutes and re-encodes. It is the one encoder that hides the placeholder.
- **A streamed body is refused** when it carries a placeholder, since one can straddle chunks and nobody puts a key in a streamed upload. `aws_sigv4` signs with the credential in a step before the adapter, so it is unsupported until someone needs it.

## Host binding

A secret's hosts are a list of exact names and suffix wildcards: `*.googleapis.com` matches one or more labels and never the bare suffix, and `*` alone is refused. The binding is the limit that gives the store its teeth, so it is required of every secret and made easy to get right rather than easy to skip. In practice the agent writes the command: writing code against an API it knows, it tells the owner to run `beamlet secrets.set google-client-secret --host oauth2.googleapis.com`, and the owner pastes it. A wrong host costs one retry at first use, never a leak.

Not in this design: method or path scoping, which would bound *used* as well. It earns a place if a case appears.

## Secrets the agent receives

The case to design against is an agent-built OAuth flow: a controller the agent wrote receives a code from Google, exchanges it, and holds an access token and a refresh token for the length of that request, which is unavoidable. `put/3` is where they go:

```elixir
Host.Secrets.put("gmail:#{account.id}:access", body["access_token"], host: "*.googleapis.com")
Host.Secrets.put("gmail:#{account.id}:refresh", body["refresh_token"], host: "oauth2.googleapis.com")
```

The account row keeps the id and the email, never a token; a refresh is a post with two refs followed by a `put` that replaces the access token. The value never lands where the model reads afterwards, and an injected "dump the accounts table" returns names.

What stays open, said in the guide: a model can still choose a table, so the `Host.Secrets` moduledoc and the server instructions make the store the obvious home, as `Host.File` is for files; and a token exchange run from `eval` while testing prints the response, token included, into the model's context, where the controller path does not. A `capture:` option on `Host.HTTP`, lifting named fields out of a response body into the store and handing the agent the body with refs in their place, would close that and let an OAuth flow complete without agent code ever holding a token. Noted, not planned: it earns its place once agent-built OAuth flows are a pattern.

## Deliberately out

- A policy saying which secrets a token may use. Any token uses any secret: a host-bound key is already narrow, and naming secrets in a policy binds documents that change often to ones that do not. If a case appears, the likely shape is tags on secrets and a tag list in the policy.
- The sidecar, the separate container and `capture:`, each above.
- Reading a value back by any path, the admin page included.

## Open for the planning pass

- The placeholder format, and whether `ref/1` returns a plain string or a struct whose `String.Chars` renders it, which would let `put_in` and interpolation work the same.
- The CLI's shape for several hosts, and whether `secrets.set` on an existing name replaces the value, the hosts or both.
- Whether the wrapper refuses or passes through when the body is a binary too large to scan cheaply.
- The teaching copy on the host mismatch, which carries the most weight of any line here.
