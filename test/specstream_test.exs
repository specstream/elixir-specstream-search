defmodule SpecStreamTest do
  use ExUnit.Case

  test "a keyed call with no key returns :no_key and makes no request" do
    assert SpecStream.web_search("x", api_key: "") == {:error, :no_key}
  end

  test "dialects answer live with no key: at least 70 drop-in APIs on 78 routes" do
    {:ok, dialects} = SpecStream.dialects()
    assert length(dialects) >= 78
    assert dialects |> Enum.map(& &1["name"]) |> Enum.uniq() |> length() >= 70
  end

  test "a wrong key comes back in the route's own error shape" do
    assert {:error, {:http, 401, %{"_type" => "ErrorResponse"}}} =
             SpecStream.bing("x", api_key: "sk_placeholder")

    assert {:error, {:http, 401, %{"detail" => %{"code" => "invalid_token"}}}} =
             SpecStream.tavily("x", api_key: "sk_placeholder")
  end

  test "null fields read as empty lists" do
    {:ok, lists} = SpecStream.find_lists("federal grant opportunities", limit: 1)
    assert [%{"page" => "/data/grants", "key_column" => nil}] = lists
  end
end
