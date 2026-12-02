defmodule SpecStream do
  @moduledoc """
  Client for SpecStream, the live web data engine, on Erlang's `:httpc` and Elixir's built-in `JSON`, with no dependency.

  One key answers SpecStream's own Search and Extract APIs and the drop-in routes that speak Google Custom Search,
  Bing Web Search v7, Tavily and Exa in their own request and reply shapes.

      {:ok, sources} = SpecStream.web_search("EU AI Act guidance")        # GET  /v1/web-search, fast tier
      {:ok, pages} = SpecStream.extract(["https://elixir-lang.org/"])     # POST /v1/extract, Markdown
      {:ok, reply} = SpecStream.google_cse("best crm")                    # GET  /customsearch/v1

  Every call returns `{:ok, value}` or `{:error, reason}`. A reply outside 2xx is
  `{:error, {:http, status, body}}` with the body decoded in that route's own error shape.
  `dialects/0` and `find_lists/2` need no key and cost nothing. Options on every call:
  `:api_key` (default: the `SPECSTREAM_API_KEY` environment variable) and `:base_url`.
  """

  @base_url "https://api.specstream.ai"
  @user_agent ~c"elixir-specstream-search/1.0"

  @doc "GET /v1/web-search on the fast tier: $1 per 1,000 searches. Returns the list of sources as maps."
  def web_search(q, opts \\ []) do
    num = Keyword.get(opts, :num, 10)

    with {:ok, key} <- key(opts),
         {:ok, reply} <-
           get(
             "/v1/web-search",
             [q: q, num: num, speed: "fast"],
             [{"authorization", "Bearer " <> key}],
             opts
           ) do
      {:ok, dig(reply, ["data", "sources"])}
    end
  end

  @doc "POST /v1/extract: the main text of 1 to 20 pages as Markdown, $0.80 per 1,000 pages."
  def extract(urls, opts \\ []) when is_list(urls) do
    with {:ok, key} <- key(opts),
         {:ok, reply} <-
           post(
             "/v1/extract",
             %{urls: Enum.take(urls, 20), format: "markdown"},
             [{"authorization", "Bearer " <> key}],
             opts
           ) do
      {:ok, dig(reply, ["data", "results"])}
    end
  end

  @doc "GET /customsearch/v1, the Google Custom Search JSON API shape. Returns the whole reply; read `\"items\"`."
  def google_cse(q, opts \\ []) do
    with {:ok, key} <- key(opts),
         do: get("/customsearch/v1", [key: key, q: q, num: Keyword.get(opts, :num, 10)], [], opts)
  end

  @doc "GET /v7.0/search, the Bing Web Search API v7 shape. Returns the whole reply; read `\"webPages\"` `\"value\"`."
  def bing(q, opts \\ []) do
    with {:ok, key} <- key(opts),
         do:
           get(
             "/v7.0/search",
             [q: q, count: Keyword.get(opts, :count, 10)],
             [{"ocp-apim-subscription-key", key}],
             opts
           )
  end

  @doc "POST /tavily/search, the Tavily shape. Returns the whole reply; read `\"results\"`."
  def tavily(q, opts \\ []) do
    with {:ok, key} <- key(opts),
         do:
           post(
             "/tavily/search",
             %{query: q, max_results: Keyword.get(opts, :max_results, 5)},
             [{"authorization", "Bearer " <> key}],
             opts
           )
  end

  @doc "POST /exa/search, the Exa shape. Returns the whole reply; read `\"results\"`."
  def exa(q, opts \\ []) do
    with {:ok, key} <- key(opts),
         do:
           post(
             "/exa/search",
             %{query: q, numResults: Keyword.get(opts, :num_results, 10)},
             [{"x-api-key", key}],
             opts
           )
  end

  @doc "Every drop-in route, live, each with the address it replaces and a cURL line. No key, nothing charged."
  def dialects(opts \\ []) do
    with {:ok, reply} <- get("/v1/search-dialects", [], [], opts),
         do: {:ok, dig(reply, ["data", "dialects"])}
  end

  @doc "The ready data lists whose title matches q, largest first. No key, nothing charged."
  def find_lists(q, opts \\ []) do
    with {:ok, reply} <-
           get("/v1/data/lists/search", [q: q, limit: Keyword.get(opts, :limit, 10)], [], opts),
         do: {:ok, dig(reply, ["lists"])}
  end

  # A list at the path, or [] when any step is missing or null.
  defp dig(reply, path) do
    case get_in(reply, Enum.map(path, &Access.key(&1))) do
      list when is_list(list) -> list
      _ -> []
    end
  rescue
    _ -> []
  end

  defp key(opts) do
    case Keyword.get(opts, :api_key) || System.get_env("SPECSTREAM_API_KEY") do
      key when is_binary(key) and key != "" -> {:ok, key}
      _ -> {:error, :no_key}
    end
  end

  defp get(path, query, headers, opts) do
    qs = if query == [], do: "", else: "?" <> URI.encode_query(query)
    request(:get, {url(path <> qs, opts), headers(headers)})
  end

  defp post(path, body, headers, opts) do
    request(:post, {url(path, opts), headers(headers), ~c"application/json", JSON.encode!(body)})
  end

  defp url(path, opts), do: String.to_charlist(Keyword.get(opts, :base_url, @base_url) <> path)

  defp headers(headers) do
    [{~c"accept", ~c"application/json"}, {~c"user-agent", @user_agent}] ++
      Enum.map(headers, fn {k, v} -> {String.to_charlist(k), String.to_charlist(v)} end)
  end

  defp request(method, req) do
    http_opts = [
      timeout: 90_000,
      connect_timeout: 20_000,
      ssl: [
        verify: :verify_peer,
        cacerts: :public_key.cacerts_get(),
        depth: 4,
        customize_hostname_check: [match_fun: :public_key.pkix_verify_hostname_match_fun(:https)]
      ]
    ]

    case :httpc.request(method, req, http_opts, body_format: :binary) do
      {:ok, {{_, status, _}, _headers, body}} when status in 200..299 -> JSON.decode(body)
      {:ok, {{_, status, _}, _headers, body}} -> {:error, {:http, status, decode_or_raw(body)}}
      {:error, reason} -> {:error, reason}
    end
  end

  defp decode_or_raw(body) do
    case JSON.decode(body) do
      {:ok, decoded} -> decoded
      _ -> body
    end
  end
end
