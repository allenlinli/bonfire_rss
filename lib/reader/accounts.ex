defmodule Bonfire.RSS.Accounts do
  @moduledoc """
  One-time read-only account views. Only the selected public YouTube channel can
  become a local RSS subscription. Tokens and private posts never enter Ecto.
  """
  @providers %{"youtube" => Bonfire.YouTube.Provider, "x" => Bonfire.X.Provider}

  def provider(name) do
    with mod when not is_nil(mod) <- Map.get(@providers, name),
         true <- Code.ensure_loaded?(mod),
         true <- function_exported?(mod, :oauth, 0) do
      mod
    else
      _ -> nil
    end
  end

  def config(service) do
    with mod when not is_nil(mod) <- provider(service), true <- mod.enabled?() do
      configuration(service, mod)
    else
      _ -> nil
    end
  end

  defp configuration(service, mod) do
    prefix = "BONFIRE_RSS_" <> String.upcase(service)
    id = System.get_env(prefix <> "_CLIENT_ID")
    secret = System.get_env(prefix <> "_CLIENT_SECRET")
    base = System.get_env("BONFIRE_RSS_PUBLIC_URL", "") |> String.trim_trailing("/")

    if id not in [nil, ""] and secret not in [nil, ""] and
         (Regex.match?(~r|^https://[a-zA-Z0-9.-]+(:[0-9]+)?$|, base) or
            (mod.loopback?() and
               Regex.match?(~r"^http://(127\.0\.0\.1|localhost):[0-9]+$", base))) do
      %{
        id: id,
        secret: secret,
        callback: base <> "/bonfire_rss/accounts/" <> service <> "/callback"
      }
    end
  end

  defp nonce, do: Base.url_encode64(:crypto.strong_rand_bytes(32), padding: false)

  def begin_auth(provider, owner, config) do
    mod = provider(provider)
    {base, _, scope} = mod.oauth()
    state = nonce()
    verifier = nonce()
    challenge = Base.url_encode64(:crypto.hash(:sha256, verifier), padding: false)

    params = [
      client_id: config.id,
      redirect_uri: config.callback,
      response_type: "code",
      scope: scope,
      state: state,
      code_challenge: challenge,
      code_challenge_method: "S256"
    ]

    {base <> "?" <> URI.encode_query(params, :rfc3986),
     %{
       owner: owner,
       provider: provider,
       state: state,
       verifier: verifier,
       expires: System.system_time(:second) + 600
     }}
  end

  def finish(provider, owner, config, pending, params, request \\ &request/2) do
    with %{owner: ^owner, provider: ^provider, state: state, verifier: verifier, expires: expires} <-
           pending,
         true <- expires > System.system_time(:second),
         %{"state" => ^state, "code" => code} when is_binary(code) and code != "" <- params,
         mod when not is_nil(mod) <- provider(provider),
         {_, url, _} <- mod.oauth(),
         form = [
           grant_type: "authorization_code",
           code: code,
           redirect_uri: config.callback,
           code_verifier: verifier
         ],
         opts = mod.token_options(form, config),
         {:ok, %{"access_token" => token}} when is_binary(token) and token != "" <-
           request.(url, [method: :post] ++ opts) do
      mod.load(token, request)
    else
      _ -> {:error, :authorization}
    end
  end

  defp request(url, opts) do
    case Req.request([url: url, redirect: false, retry: false, receive_timeout: 8000] ++ opts) do
      {:ok, %{status: 200, body: body}} when is_map(body) -> {:ok, body}
      _ -> {:error, :unavailable}
    end
  rescue
    _ -> {:error, :unavailable}
  end
end
