defmodule GermanB1.Fixtures do
  alias GermanB1.Profiles

  def profile_fixture(attrs \\ %{}) do
    attrs = Map.new(attrs, fn {k, v} -> {to_string(k), v} end)
    {:ok, profile} = Profiles.create_profile(%{"name" => Map.get(attrs, "name", "Testprofil")})
    profile
  end
end
