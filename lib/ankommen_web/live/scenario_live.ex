defmodule AnkommenWeb.ScenarioLive do
  use AnkommenWeb, :live_view

  alias Ankommen.{Seed, Study}

  @impl true
  def mount(params, _session, socket) do
    case Map.get(params, "slug") do
      nil -> {:ok, mount_index(socket)}
      slug -> {:ok, mount_show(socket, slug)}
    end
  end

  defp mount_index(socket) do
    progress = Study.scenario_progress(socket.assigns.current_profile.id)

    items =
      Enum.map(Seed.load_scenarios(), fn scenario ->
        slug = scenario["id"]
        prog = Map.get(progress, String.to_atom(slug), empty_progress())
        %{scenario: scenario, progress: prog}
      end)

    assign(socket,
      page_title: "Szenarien",
      items: items,
      scenario: nil,
      not_found: false,
      search: "",
      phrase_states: %{}
    )
  end

  defp mount_show(socket, slug) do
    case Seed.get_scenario(slug) do
      nil ->
        assign(socket,
          page_title: "Szenario",
          scenario: nil,
          not_found: true,
          progress: empty_progress(),
          search: "",
          phrase_states: %{}
        )

      scenario ->
        profile_id = socket.assigns.current_profile.id

        progress =
          Map.get(Study.scenario_progress(profile_id), String.to_atom(slug), empty_progress())

        assign(socket,
          page_title: scenario["title"],
          scenario: scenario,
          not_found: false,
          progress: progress,
          search: "",
          phrase_states: Study.scenario_item_states(profile_id, String.to_atom(slug))
        )
    end
  end

  @impl true
  def handle_event("search", %{"q" => query}, socket) do
    {:noreply, assign(socket, :search, to_string(query))}
  end

  def handle_event("search", _params, socket), do: {:noreply, socket}

  defp filtered_phrases(phrases, search) do
    q = search |> to_string() |> String.trim() |> String.downcase()

    if q == "" do
      phrases
    else
      Enum.filter(phrases, fn phrase ->
        [phrase["answer"], phrase["english"], phrase["prompt"], phrase["explanation"]]
        |> Enum.any?(fn value -> String.contains?(String.downcase(value || ""), q) end)
      end)
    end
  end

  defp phrase_state(states, phrase_id) do
    Map.get(states, phrase_id, %{seen: 0, total: 0, label: "Neu"})
  end

  defp empty_progress do
    %{
      phrase_total: 0,
      phrase_seen: 0,
      phrase_mature: 0,
      word_total: 0,
      word_seen: 0,
      word_mature: 0,
      skills: []
    }
  end
end
