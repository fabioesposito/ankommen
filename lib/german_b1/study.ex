defmodule GermanB1.Study do
  @moduledoc "Study context: cards, settings, seeding, queue, reviews and progress."

  import Ecto.Query

  alias GermanB1.{Curriculum, Grammar, Repo, Scheduler, Speech}
  alias GermanB1.Study.{Card, CardState, Review, Setting}

  @day_seconds 86_400

  @per_page 50
  @track_strings %{
    "wortschatz" => :wortschatz,
    "arbeit" => :arbeit,
    "alltag" => :alltag,
    "behoerde" => :behoerde,
    "sprache" => :sprache
  }
  @kind_strings %{
    "recognize" => :recognize,
    "produce" => :produce,
    "cloze" => :cloze,
    "listen" => :listen,
    "speak" => :speak
  }
  @state_strings %{"new" => :new, "learning" => :learning, "review" => :review}

  # SETTINGS -------------------------------------------------------------------

  def get_settings(today \\ Date.utc_today()) do
    case Repo.get(Setting, 1) do
      nil ->
        Repo.insert!(%Setting{
          id: 1,
          new_per_day: 10,
          start_date: today
        })

      setting ->
        setting
    end
  end

  def update_settings(attrs) do
    attrs = Map.take(attrs, ["new_per_day", :new_per_day])
    setting = get_settings()
    raw = Map.get(attrs, "new_per_day", Map.get(attrs, :new_per_day))

    if is_binary(raw) and String.trim(raw) == "" do
      {:error,
       setting
       |> Ecto.Changeset.change()
       |> Ecto.Changeset.add_error(:new_per_day, "can't be blank")}
    else
      setting
      |> Setting.changeset(attrs)
      |> Repo.update()
    end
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
      item_key: seed_get(card, "item_key"),
      grammar_topic: seed_get(card, "grammar_topic"),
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
      kind: parse_kind(Map.get(filters, "kind", "all")),
      grammar_topic: parse_grammar_topic(Map.get(filters, "grammar_topic", "all")),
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
    |> filter_kind(filters.kind)
    |> filter_grammar_topic(filters.grammar_topic)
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

  defp filter_kind(query, nil), do: query
  defp filter_kind(query, kind), do: from(c in query, where: c.kind == ^kind)

  defp filter_grammar_topic(query, nil), do: query

  defp filter_grammar_topic(query, topic),
    do: from(c in query, where: c.grammar_topic == ^topic)

  defp filter_week(query, nil), do: query
  defp filter_week(query, week), do: from(c in query, where: c.week == ^week)

  defp filter_state(query, nil), do: query
  defp filter_state(query, state), do: from([c, s] in query, where: s.state == ^state)

  defp parse_track(value) when is_atom(value), do: Map.get(@track_strings, Atom.to_string(value))
  defp parse_track(value) when is_binary(value), do: Map.get(@track_strings, value)
  defp parse_track(_), do: nil

  defp parse_kind(value) when is_atom(value), do: Map.get(@kind_strings, Atom.to_string(value))
  defp parse_kind(value) when is_binary(value), do: Map.get(@kind_strings, value)
  defp parse_kind(_), do: nil

  defp parse_grammar_topic(value) when is_binary(value) do
    case String.trim(value) do
      "" -> nil
      "all" -> nil
      topic -> topic
    end
  end

  defp parse_grammar_topic(_), do: nil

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

  # QUEUE AND REVIEWS ----------------------------------------------------------

  def build_queue(now \\ DateTime.utc_now(), opts \\ []) do
    now = DateTime.truncate(now, :second)
    settings = get_settings(DateTime.to_date(now))
    today = DateTime.to_date(now)
    day_start = utc_day_start(today)
    day_end = DateTime.add(day_start, @day_seconds, :second)
    remaining = max(settings.new_per_day - count_new_introduced(day_start, day_end), 0)

    due =
      from(c in Card,
        join: s in assoc(c, :state),
        where: s.state in [:learning, :review] and s.due_at <= ^now,
        order_by: [asc: s.due_at, asc: c.id],
        preload: [state: s]
      )
      |> apply_queue_opts(opts)
      |> Repo.all()

    new_cards =
      if remaining > 0 do
        from(c in Card,
          join: s in assoc(c, :state),
          where: s.state == :new,
          order_by: [asc: c.week, asc: c.position, asc: c.id],
          limit: ^remaining,
          preload: [state: s]
        )
        |> apply_queue_opts(opts)
        |> Repo.all()
      else
        []
      end

    due ++ new_cards
  end

  defp apply_queue_opts(query, opts) do
    query =
      if Speech.configured?() do
        query
      else
        from(c in query, where: c.kind != :speak)
      end

    query =
      case Keyword.get(opts, :kind) do
        nil -> query
        kind -> from(c in query, where: c.kind == ^kind)
      end

    case Keyword.get(opts, :grammar_topic) do
      nil -> query
      topic -> from(c in query, where: c.grammar_topic == ^topic)
    end
  end

  def review_card(card_id, rating, now \\ DateTime.utc_now()) do
    with rating when not is_nil(rating) <- normalize_rating(rating) do
      now = DateTime.truncate(now, :second)

      result =
        Repo.transaction(fn ->
          case Repo.get(Card, card_id) do
            nil ->
              Repo.rollback(:not_found)

            card ->
              case Repo.get_by(CardState, card_id: card.id) do
                nil -> Repo.rollback(:not_found)
                state -> apply_review(card, state, rating, now)
              end
          end
        end)

      case result do
        {:ok, card} -> {:ok, card}
        {:error, reason} -> {:error, reason}
      end
    else
      _ -> {:error, :invalid_rating}
    end
  end

  defp apply_review(card, state, rating, now) do
    prev_state = state.state
    next = Scheduler.apply(state, rating, now)

    state_attrs =
      next
      |> Map.take([:state, :due_at, :interval_days, :ease, :repetitions, :lapses, :step])
      |> Map.put(:introduced_at, state.introduced_at || now)

    review_attrs = %{
      card_id: card.id,
      rating: Scheduler.rating_value(rating),
      prev_state: prev_state,
      new_state: next.state,
      reviewed_at: now,
      interval_after: next.interval_days
    }

    with {:ok, _updated_state} <- state |> CardState.changeset(state_attrs) |> Repo.update(),
         {:ok, _review} <- Repo.insert(Review.changeset(%Review{}, review_attrs)) do
      Repo.preload(card, :state, force: true)
    else
      {:error, changeset} -> Repo.rollback(changeset)
    end
  end

  defp normalize_rating(rating) when rating in [:again, :hard, :good, :easy], do: rating
  defp normalize_rating(rating) when is_integer(rating), do: Scheduler.rating_from_int(rating)
  defp normalize_rating(_), do: nil

  # DASHBOARD ------------------------------------------------------------------

  def dashboard(now \\ DateTime.utc_now()) do
    now = DateTime.truncate(now, :second)
    today = DateTime.to_date(now)
    settings = get_settings(today)
    day_start = utc_day_start(today)
    day_end = DateTime.add(day_start, @day_seconds, :second)
    configured? = Speech.configured?()

    day = max(Date.diff(today, settings.start_date) + 1, 1)

    rows =
      Repo.all(
        from c in Card,
          join: s in assoc(c, :state),
          select:
            {c.source, c.track, c.kind, c.week, c.grammar_topic, c.item_key, s.state,
             s.interval_days, s.due_at}
      )
      |> then(fn rows ->
        if configured?, do: rows, else: Enum.reject(rows, fn row -> elem(row, 2) == :speak end)
      end)

    review_rows =
      Repo.all(
        from r in Review,
          join: c in Card,
          on: c.id == r.card_id,
          select: {r.prev_state, r.reviewed_at, c.kind}
      )
      |> then(fn rows ->
        if configured?, do: rows, else: Enum.reject(rows, fn row -> elem(row, 2) == :speak end)
      end)

    new_introduced_today =
      Enum.count(review_rows, fn {prev, at, _kind} ->
        prev == :new and DateTime.compare(at, day_start) != :lt and
          DateTime.compare(at, day_end) == :lt
      end)

    remaining_allowance = max(settings.new_per_day - new_introduced_today, 0)
    new_available = Enum.count(rows, fn {_, _, _, _, _, _, state, _, _} -> state == :new end)

    seed_rows =
      Enum.filter(rows, fn {source, _, _, _, _, _, _, _, _} -> source == :seed end)

    seed_seen_rows =
      Enum.reject(seed_rows, fn {_, _, _, _, _, _, state, _, _} -> state == :new end)

    seed_mature =
      Enum.count(seed_seen_rows, fn {_, _, _, _, _, _, _, interval, _} -> interval >= 21 end)

    custom_rows =
      Enum.filter(rows, fn {source, _, _, _, _, _, _, _, _} -> source == :user end)

    custom_seen =
      Enum.count(custom_rows, fn {_, _, _, _, _, _, state, _, _} -> state != :new end)

    vocab_rows =
      Enum.filter(seed_rows, fn {_, track, _, _, _, item_key, _, _, _} ->
        track == :wortschatz and not is_nil(item_key)
      end)

    produce_rows =
      Enum.filter(vocab_rows, fn {_, _, kind, _, _, _, _, _, _} -> kind == :produce end)

    items_total = vocab_rows |> Enum.map(&elem(&1, 5)) |> Enum.uniq() |> length()
    items_seen = count_seen_item_keys(produce_rows)
    items_mature = count_mature_item_keys(produce_rows)

    vocab = %{
      items_seen: items_seen,
      items_total: items_total,
      items_mature: items_mature,
      skills: [
        skill_metrics(vocab_rows, :listen, "Hören"),
        skill_metrics(vocab_rows, :speak, "Sprechen")
      ]
    }

    grammar_rows =
      Enum.filter(seed_rows, fn {_, _, _, _, grammar_topic, _, _, _, _} ->
        not is_nil(grammar_topic)
      end)

    grammar_seen_rows =
      Enum.reject(grammar_rows, fn {_, _, _, _, _, _, state, _, _} -> state == :new end)

    grammar = %{
      topics_started: grammar_seen_rows |> Enum.map(&elem(&1, 4)) |> Enum.uniq() |> length(),
      topics_total: length(Grammar.topics()),
      exercises_seen: length(grammar_seen_rows),
      exercises_total: length(grammar_rows),
      exercises_mature:
        Enum.count(grammar_seen_rows, fn {_, _, _, _, _, _, _, interval, _} -> interval >= 21 end)
    }

    tracks =
      Enum.map(Curriculum.tracks(), fn track ->
        label = Curriculum.track_label(track)

        if track == :wortschatz do
          %{track: track, label: label, seen: items_seen, total: items_total, unit: :items}
        else
          track_rows = Enum.filter(seed_rows, fn {_, t, _, _, _, _, _, _, _} -> t == track end)

          seen =
            Enum.count(track_rows, fn {_, _, _, _, _, _, state, _, _} -> state != :new end)

          %{track: track, label: label, seen: seen, total: length(track_rows), unit: :cards}
        end
      end)

    weeks =
      for week <- 1..12 do
        week_rows = Enum.filter(seed_rows, fn {_, _, _, w, _, _, _, _, _} -> w == week end)

        %{
          week: week,
          seen: Enum.count(week_rows, fn {_, _, _, _, _, _, state, _, _} -> state != :new end),
          total: length(week_rows),
          title: Curriculum.week_title(week)
        }
      end

    learning_due = count_due(rows, :learning, now)
    review_due = count_due(rows, :review, now)

    due_times =
      for {_source, _track, _kind, _week, _grammar, _item, state, _interval, %DateTime{} = due} <-
            rows,
          state in [:learning, :review],
          do: due

    review_dates = Enum.map(review_rows, fn {_prev, at, _kind} -> DateTime.to_date(at) end)
    review_counts_by_date = Enum.frequencies(review_dates)

    activity_dates = for offset <- -13..0, do: Date.add(today, offset)

    activity =
      Enum.map(activity_dates, fn date ->
        %{
          date: date,
          label: Curriculum.weekday_label(Date.day_of_week(date)),
          count: Map.get(review_counts_by_date, date, 0)
        }
      end)

    %{
      settings: settings,
      day: day,
      learning_due: learning_due,
      review_due: review_due,
      due_reviews: learning_due + review_due,
      new_introduced_today: new_introduced_today,
      new_left: min(remaining_allowance, new_available),
      reviews_today: Map.get(review_counts_by_date, today, 0),
      total_reviews: length(review_rows),
      streak: compute_streak(review_dates, today),
      seed_seen: length(seed_seen_rows),
      seed_total: length(seed_rows),
      seed_mature: seed_mature,
      custom_seen: custom_seen,
      custom_total: length(custom_rows),
      tracks: tracks,
      weeks: weeks,
      vocab: vocab,
      grammar: grammar,
      forecast: build_forecast(due_times, today),
      activity: activity
    }
  end

  defp count_seen_item_keys(rows) do
    rows
    |> Enum.filter(fn {_, _, _, _, _, _, state, _, _} -> state != :new end)
    |> Enum.map(&elem(&1, 5))
    |> Enum.uniq()
    |> length()
  end

  defp count_mature_item_keys(rows) do
    rows
    |> Enum.filter(fn {_, _, _, _, _, _, state, interval, _} ->
      state != :new and interval >= 21
    end)
    |> Enum.map(&elem(&1, 5))
    |> Enum.uniq()
    |> length()
  end

  defp skill_metrics(rows, kind, label) do
    kind_rows = Enum.filter(rows, fn {_, _, k, _, _, _, _, _, _} -> k == kind end)

    %{
      kind: kind,
      label: label,
      seen: Enum.count(kind_rows, fn {_, _, _, _, _, _, state, _, _} -> state != :new end),
      mature:
        Enum.count(kind_rows, fn {_, _, _, _, _, _, state, interval, _} ->
          state != :new and interval >= 21
        end),
      total: length(kind_rows)
    }
  end

  defp count_due(rows, state, now) do
    Enum.count(rows, fn {_source, _track, _kind, _week, _grammar, _item, row_state, _interval,
                         due} ->
      row_state == state and match?(%DateTime{}, due) and DateTime.compare(due, now) != :gt
    end)
  end

  defp build_forecast(due_times, today) do
    dates = for offset <- 0..6, do: Date.add(today, offset)
    counts = Map.new(dates, &{&1, 0})

    counts =
      Enum.reduce(due_times, counts, fn due, acc ->
        due_date = DateTime.to_date(due)

        bucket =
          if Date.compare(due_date, today) == :lt do
            today
          else
            due_date
          end

        if Map.has_key?(acc, bucket), do: Map.update!(acc, bucket, &(&1 + 1)), else: acc
      end)

    Enum.map(dates, fn date ->
      %{
        date: date,
        label: Curriculum.weekday_label(Date.day_of_week(date)),
        count: Map.get(counts, date, 0)
      }
    end)
  end

  defp compute_streak(review_dates, today) do
    set = MapSet.new(review_dates)
    yesterday = Date.add(today, -1)

    start =
      cond do
        MapSet.member?(set, today) -> today
        MapSet.member?(set, yesterday) -> yesterday
        true -> nil
      end

    case start do
      nil -> 0
      date -> count_streak_back(set, date, 0)
    end
  end

  defp count_streak_back(set, date, count) do
    if MapSet.member?(set, date) do
      count_streak_back(set, Date.add(date, -1), count + 1)
    else
      count
    end
  end

  defp count_new_introduced(day_start, day_end) do
    query =
      from(r in Review,
        join: c in Card,
        on: c.id == r.card_id,
        where: r.prev_state == :new and r.reviewed_at >= ^day_start and r.reviewed_at < ^day_end
      )

    query =
      if Speech.configured?() do
        query
      else
        from([r, c] in query, where: c.kind != :speak)
      end

    Repo.one(from([r, _c] in query, select: count(r.id)))
  end

  def grammar_progress do
    from(c in Card,
      join: s in assoc(c, :state),
      where: not is_nil(c.grammar_topic),
      select: {c.grammar_topic, s.state}
    )
    |> Repo.all()
    |> Enum.reduce(%{}, fn {topic, state}, acc ->
      entry = Map.get(acc, topic, %{seen: 0, total: 0})

      Map.put(acc, topic, %{
        seen: entry.seen + if(state == :new, do: 0, else: 1),
        total: entry.total + 1
      })
    end)
  end

  defp utc_day_start(date), do: DateTime.new!(date, ~T[00:00:00], "Etc/UTC")
end
