defmodule GermanB1Web.GrammarLive do
  use GermanB1Web, :live_view

  alias GermanB1.{Curriculum, Grammar, Study}

  @impl true
  def mount(params, _session, socket) do
    case Map.get(params, "id") do
      nil -> {:ok, mount_index(socket)}
      id -> {:ok, mount_show(socket, id)}
    end
  end

  defp mount_show(socket, id) do
    topic = Grammar.get(id)
    progress = Study.grammar_progress()

    assign(socket,
      page_title: if(topic, do: topic["title"], else: "Grammatik"),
      topic: topic,
      not_found: is_nil(topic),
      progress: Map.get(progress, id, %{seen: 0, total: 0})
    )
  end

  defp mount_index(socket) do
    topics = Grammar.topics()
    progress = Study.grammar_progress()

    grouped =
      for module <- 1..12,
          module_topics = Enum.filter(topics, &(&1["module"] == module)),
          module_topics != [] do
        %{
          module: module,
          title: Curriculum.week_title(module),
          topics:
            Enum.map(module_topics, fn topic ->
              Map.put(topic, "progress", Map.get(progress, topic["id"], %{seen: 0, total: 0}))
            end)
        }
      end

    assign(socket,
      page_title: "Grammatik",
      grouped: grouped,
      topic: nil,
      not_found: false,
      progress: %{seen: 0, total: 0}
    )
  end
end
