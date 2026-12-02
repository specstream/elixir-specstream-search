defmodule Mix.Tasks.Specstream do
  @shortdoc "Live web search and extraction with SpecStream: check | search | extract | cse | bing | tavily | exa"
  @moduledoc """
      mix specstream check                 live, no key, nothing charged
      mix specstream search QUERY          GET  /v1/web-search
      mix specstream extract URL...        POST /v1/extract
      mix specstream cse | bing | tavily | exa QUERY
  """
  use Mix.Task

  @impl Mix.Task
  def run([command | rest]) do
    Application.ensure_all_started(:specstream)
    q = Enum.join(rest, " ")

    result =
      case command do
        "check" ->
          check()

        "search" ->
          with {:ok, s} <- SpecStream.web_search(q), do: show(s, "title", "url")

        "extract" ->
          with {:ok, pages} <- SpecStream.extract(rest), do: Enum.each(pages, &page/1)

        "cse" ->
          with {:ok, r} <- SpecStream.google_cse(q), do: show(r["items"], "title", "link")

        "bing" ->
          with {:ok, r} <- SpecStream.bing(q),
               do: show(get_in(r, ["webPages", "value"]), "name", "url")

        "tavily" ->
          with {:ok, r} <- SpecStream.tavily(q), do: show(r["results"], "title", "url")

        "exa" ->
          with {:ok, r} <- SpecStream.exa(q), do: show(r["results"], "title", "url")

        _ ->
          {:error, {:unknown_command, command}}
      end

    case result do
      {:error, :no_key} ->
        Mix.raise(
          "Set SPECSTREAM_API_KEY: create a key under Agents & API at https://specstream.ai/workspace"
        )

      {:error, {:http, status, body}} ->
        Mix.raise("HTTP #{status}: #{String.slice(inspect(body), 0, 300)}")

      {:error, reason} ->
        Mix.raise(inspect(reason))

      _ ->
        :ok
    end
  end

  def run(_), do: Mix.shell().info(@moduledoc)

  defp check do
    with {:ok, dialects} <- SpecStream.dialects(),
         {:ok, lists} <- SpecStream.find_lists("nonprofits", limit: 3) do
      names = dialects |> Enum.map(& &1["name"]) |> Enum.uniq() |> length()

      IO.puts(
        "API reachable: #{names} drop-in APIs on #{length(dialects)} routes at https://api.specstream.ai"
      )

      for d <- dialects,
          d["id"] in ~w(google bing tavily exa),
          do: IO.puts("  #{String.pad_trailing(d["name"] || "", 32)} replaces #{d["replaces"]}")

      for l <- lists,
          do:
            IO.puts(
              "  ready list: #{String.pad_leading(to_string(l["rows"] || 0), 9)} rows  #{l["page"]}"
            )

      if System.get_env("SPECSTREAM_API_KEY") in [nil, ""],
        do:
          IO.puts(
            "SPECSTREAM_API_KEY is not set: search, extract and the drop-in routes need it (Agents & API at https://specstream.ai/workspace)"
          )

      :ok
    end
  end

  defp show(items, title, url) do
    (items || [])
    |> Enum.with_index(1)
    |> Enum.each(fn {it, i} -> IO.puts("#{i}. #{it[title]}\n   #{it[url]}") end)
  end

  defp page(p) do
    text = p["text"] || ""
    text = if String.length(text) > 1500, do: String.slice(text, 0, 1500) <> "...", else: text
    IO.puts("# #{p["title"]} (#{p["url"]}, #{p["status"]})\n#{text}\n")
  end
end
