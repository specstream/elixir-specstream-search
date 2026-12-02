defmodule SpecStream.MixProject do
  use Mix.Project

  def project do
    [
      app: :specstream,
      version: "1.0.0",
      elixir: "~> 1.18",
      start_permanent: Mix.env() == :prod,
      deps: [],
      description:
        "Live web search, page extraction and Google CSE, Bing v7, Tavily and Exa drop-in routes on :httpc",
      source_url: "https://github.com/specstream/elixir-specstream-search",
      package: [licenses: ["MIT"], links: %{"SpecStream" => "https://specstream.ai/search-api"}]
    ]
  end

  def application do
    [extra_applications: [:logger, :inets, :ssl, :public_key]]
  end
end
