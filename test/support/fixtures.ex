defmodule Ankommen.Fixtures do
  alias Ankommen.Profiles

  def profile_fixture(attrs \\ %{}) do
    attrs = Map.new(attrs, fn {k, v} -> {to_string(k), v} end)
    {:ok, profile} = Profiles.create_profile(%{"name" => Map.get(attrs, "name", "Testprofil")})
    profile
  end
end
