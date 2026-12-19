defmodule GermanB1.Study do
  @moduledoc "Study context: cards, settings, seeding, queue, reviews and progress."

  import Ecto.Query

  alias GermanB1.Repo
  alias GermanB1.Study.{Card, CardState, Setting}

  @per_page 50
  @track_strings %{
    "arbeit" => :arbeit,
    "alltag" => :alltag,
    "behoerde" => :behoerde,
    "sprache" => :sprache
  }
  @state_strings %{"new" => :new, "learning" => :learning, "review" => :review}

  # SETTINGS -------------------------------------------------------------------

  def get_settings(today \\ Date.utc_today()) do
    case Repo.get(Setting, 1) do
      nil ->
        Repo.insert!(%Setting{
          id: 1,
          new_per_day: 5,
          start_date: today,
          target_date: Date.add(today, 90)
        })

      setting ->
        setting
    end
  end

  def update_settings(attrs) do
    attrs = Map.take(attrs, ["new_per_day", :new_per_day])

    get_settings()
    |> Setting.changeset(attrs)
    |> Repo.update()
  end

  # SEEDING --------------------------------------------------------------------

  def import_seed(cards) when is_list(cards) do
    get_settings()

    result =
      Repo.transaction(fn ->
        cards
        |> Enum.with_index()
        |> Enum.reduce(%{inserted: 0, updated: 0}, fn {card, index}, acc ->
          attrs = normalize_seed_attrs(card, index)

          case find_seed_card(attrs.external_id) do
            nil ->
              insert_seed_card(attrs, acc)

            existing ->
              update_seed_card(existing, attrs, acc)
          end
        end)
      end)

    case result do
      {:ok, %{inserted: inserted, updated: updated}} ->
        {:ok, %{inserted: inserted, updated: updated, total: inserted + updated}}

      {:error, %Ecto.Changeset{} = changeset} ->
        {:error, changeset}

      {:error, other} ->
        {:error, other}
    end
  end

  defp normalize_seed_attrs(card, index) do
    %{
      external_id: seed_get(card, "id") || seed_get(card, "external_id"),
      prompt: seed_get(card, "prompt"),
      answer: seed_get(card, "answer"),
      example: seed_get(card, "example"),
      explanation: seed_get(card, "explanation"),
      track: seed_get(card, "track"),
      kind: seed_get(card, "kind"),
      week: seed_get(card, "week"),
      position: index,
      source: :seed
    }
  end

  defp seed_get(card, key) do
    case Map.fetch(card, key) do
      {:ok, value} -> value
      :error -> Map.get(card, String.to_atom(key))
    end
  end

  defp find_seed_card(nil), do: nil
  defp find_seed_card(external_id), do: Repo.get_by(Card, external_id: external_id)

  defp insert_seed_card(attrs, acc) do
    changeset = Card.seed_changeset(%Card{}, attrs)

    with {:ok, card} <- Repo.insert(changeset),
         {:ok, _state} <- Repo.insert(CardState.changeset(%CardState{}, %{card_id: card.id})) do
      %{acc | inserted: acc.inserted + 1}
    else
      {:error, changeset} -> Repo.rollback(changeset)
    end
  end

  defp update_seed_card(card, attrs, acc) do
    case card |> Card.seed_changeset(attrs) |> Repo.update() do
      {:ok, _card} -> %{acc | updated: acc.updated + 1}
      {:error, changeset} -> Repo.rollback(changeset)
    end
  end

  # CUSTOM CARDS ---------------------------------------------------------------

  def create_card(attrs) do
    result =
      Repo.transaction(fn ->
        position = next_custom_position()

        changeset =
          %Card{source: :user, week: 0, kind: :produce, position: position}
          |> Card.custom_changeset(attrs)

        with {:ok, card} <- Repo.insert(changeset),
             {:ok, _state} <- Repo.insert(CardState.changeset(%CardState{}, %{card_id: card.id})) do
          Repo.preload(card, :state)
        else
          {:error, changeset} -> Repo.rollback(changeset)
        end
      end)

    result
  end

  defp next_custom_position do
    max_position =
      Repo.one(
        from c in Card,
          where: c.week == 0,
          select: max(c.position)
      )

    (max_position || -1) + 1
  end

  # BROWSING -------------------------------------------------------------------

  def list_cards(filters \\ %{}) when is_map(filters) do
    filters = normalize_filters(filters)
    base = filtered_cards_query(filters)
    total = Repo.aggregate(base, :count, :id)
    total_pages = max(ceil(total / @per_page), 1)
    page = filters.page |> max(1) |> min(total_pages)
    offset = (page - 1) * @per_page

    cards =
      base
      |> order_by([c], asc: c.week, asc: c.position, asc: c.id)
      |> limit(@per_page)
      |> offset(^offset)
      |> preload(:state)
      |> Repo.all()

    %{cards: cards, total: total, page: page, total_pages: total_pages}
  end

  defp normalize_filters(filters) do
    %{
      q: filters |> Map.get("q", "") |> to_string() |> String.trim(),
      track: parse_track(Map.get(filters, "track", "all")),
      week: parse_week(Map.get(filters, "week", "all")),
      state: parse_state(Map.get(filters, "state", "all")),
      page: parse_page(Map.get(filters, "page", "1"))
    }
  end

  defp filtered_cards_query(filters) do
    query = from c in Card, join: s in assoc(c, :state)

    query
    |> filter_search(filters.q)
    |> filter_track(filters.track)
    |> filter_week(filters.week)
    |> filter_state(filters.state)
  end

  defp filter_search(query, ""), do: query

  defp filter_search(query, q) do
    pattern = "%" <> q <> "%"

    from c in query,
      where:
        like(c.prompt, ^pattern) or like(c.answer, ^pattern) or like(c.example, ^pattern) or
          like(c.explanation, ^pattern)
  end

  defp filter_track(query, nil), do: query
  defp filter_track(query, track), do: from(c in query, where: c.track == ^track)

  defp filter_week(query, nil), do: query
  defp filter_week(query, week), do: from(c in query, where: c.week == ^week)

  defp filter_state(query, nil), do: query
  defp filter_state(query, state), do: from([c, s] in query, where: s.state == ^state)

  defp parse_track(value) when is_atom(value), do: Map.get(@track_strings, Atom.to_string(value))
  defp parse_track(value) when is_binary(value), do: Map.get(@track_strings, value)
  defp parse_track(_), do: nil

  defp parse_state(value) when is_atom(value), do: Map.get(@state_strings, Atom.to_string(value))
  defp parse_state(value) when is_binary(value), do: Map.get(@state_strings, value)
  defp parse_state(_), do: nil

  defp parse_week(value) when is_integer(value) and value >= 0 and value <= 12, do: value

  defp parse_week(value) when is_binary(value) do
    case Integer.parse(value) do
      {week, ""} when week >= 0 and week <= 12 -> week
      _ -> nil
    end
  end

  defp parse_week(_), do: nil

  defp parse_page(value) when is_integer(value), do: max(value, 1)

  defp parse_page(value) when is_binary(value) do
    case Integer.parse(value) do
      {page, _} -> max(page, 1)
      :error -> 1
    end
  end

  defp parse_page(_), do: 1
end
