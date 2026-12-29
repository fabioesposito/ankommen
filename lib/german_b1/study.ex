defmodule GermanB1.Study do
  @moduledoc "Study context: cards, settings, seeding, queue, reviews and progress."

  import Ecto.Query

  alias GermanB1.{Curriculum, Missions, Repo, Scheduler, Seed, Speech}
  alias GermanB1.Missions.{Mission, MissionCard}
  alias GermanB1.Profiles.Profile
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
    "speak" => :speak,
    "understand" => :understand
  }
  @active_scenarios [:nachbarn, :alltag, :behoerde, :arbeit]
  @state_strings %{"new" => :new, "learning" => :learning, "review" => :review}
  @scenario_strings %{
    "nachbarn" => :nachbarn,
    "alltag" => :alltag,
    "behoerde" => :behoerde,
    "arbeit" => :arbeit
  }
  @item_type_strings %{"phrase" => :phrase, "vocab" => :vocab}

  # SETTINGS -------------------------------------------------------------------

  def get_settings(profile_id, today \\ Date.utc_today()) do
    case Repo.get_by(Setting, profile_id: profile_id) do
      nil ->
        Repo.insert!(%Setting{
          profile_id: profile_id,
          new_per_day: 6,
          start_date: today
        })

      setting ->
        setting
    end
  end

  def update_settings(profile_id, attrs) do
    attrs = Map.take(attrs, ["new_per_day", :new_per_day])
    setting = get_settings(profile_id)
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
    result =
      Repo.transaction(fn ->
        profile_ids = Repo.all(from p in Profile, select: p.id)

        acc =
          cards
          |> Enum.with_index()
          |> Enum.reduce(%{inserted: 0, updated: 0}, fn {card, index}, acc ->
            attrs = normalize_seed_attrs(card, index)

            case find_seed_card(attrs.external_id) do
              nil ->
                insert_seed_card(attrs, profile_ids, acc)

              existing ->
                update_seed_card(existing, attrs, acc)
            end
          end)

        Missions.seed_all()
        acc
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

  def replace_seed(cards) when is_list(cards) do
    result =
      Repo.transaction(fn ->
        profile_ids = Repo.all(from p in Profile, select: p.id)

        acc =
          cards
          |> Enum.with_index()
          |> Enum.reduce(%{inserted: 0, updated: 0}, fn {card, index}, acc ->
            attrs = normalize_seed_attrs(card, index)

            case find_seed_card(attrs.external_id) do
              nil -> insert_seed_card(attrs, profile_ids, acc)
              existing -> update_seed_card(existing, attrs, acc)
            end
          end)

        keep_ids =
          cards
          |> Enum.map(&(seed_get(&1, "id") || seed_get(&1, "external_id")))
          |> Enum.reject(&is_nil/1)

        stale_query =
          from c in Card,
            where:
              c.source == :seed and (is_nil(c.external_id) or c.external_id not in ^keep_ids),
            select: c.id

        stale_ids = Repo.all(stale_query)

        if stale_ids != [] do
          Repo.delete_all(from r in Review, where: r.card_id in ^stale_ids)
          Repo.delete_all(from s in CardState, where: s.card_id in ^stale_ids)
          Repo.delete_all(from mc in MissionCard, where: mc.card_id in ^stale_ids)
          Repo.delete_all(from c in Card, where: c.id in ^stale_ids)
        end

        Missions.seed_all()
        Map.put(acc, :removed, length(stale_ids))
      end)

    case result do
      {:ok, %{inserted: inserted, updated: updated, removed: removed}} ->
        {:ok,
         %{inserted: inserted, updated: updated, total: inserted + updated, removed: removed}}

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
      scenario: seed_get(card, "scenario"),
      item_type: seed_get(card, "item_type"),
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

  defp insert_seed_card(attrs, profile_ids, acc) do
    changeset = Card.seed_changeset(%Card{}, attrs)

    with {:ok, card} <- Repo.insert(changeset),
         :ok <- insert_states_for_profiles(card.id, profile_ids) do
      %{acc | inserted: acc.inserted + 1}
    else
      {:error, changeset} -> Repo.rollback(changeset)
    end
  end

  defp insert_states_for_profiles(card_id, profile_ids) do
    Enum.each(profile_ids, fn profile_id ->
      %CardState{}
      |> CardState.changeset(%{card_id: card_id, profile_id: profile_id})
      |> Repo.insert!()
    end)

    :ok
  end

  defp update_seed_card(card, attrs, acc) do
    case card |> Card.seed_changeset(attrs) |> Repo.update() do
      {:ok, _card} -> %{acc | updated: acc.updated + 1}
      {:error, changeset} -> Repo.rollback(changeset)
    end
  end

  def scenario_progress(profile_id) do
    configured? = Speech.configured?()

    rows =
      Repo.all(
        from c in Card,
          join: s in CardState,
          on: s.card_id == c.id and s.profile_id == ^profile_id,
          where: c.scenario in ^@active_scenarios,
          select: {c.scenario, c.item_type, c.kind, c.item_key, s.state, s.interval_days}
      )
      |> then(fn rows ->
        if configured?, do: rows, else: Enum.reject(rows, fn row -> elem(row, 2) == :speak end)
      end)

    Map.new(@active_scenarios, fn slug ->
      slug_rows = Enum.filter(rows, &(elem(&1, 0) == slug))
      phrase_rows = Enum.filter(slug_rows, &(elem(&1, 1) == :phrase))
      word_rows = Enum.filter(slug_rows, &(elem(&1, 1) == :vocab))

      skills =
        for kind <- [:produce, :speak, :understand, :listen] do
          kind_rows = Enum.filter(phrase_rows, &(elem(&1, 2) == kind))

          %{
            kind: kind,
            label: skill_label(kind),
            seen: Enum.count(kind_rows, fn row -> elem(row, 4) != :new end),
            mature:
              Enum.count(kind_rows, fn row ->
                elem(row, 4) != :new and elem(row, 5) >= 21
              end),
            total: length(kind_rows)
          }
        end

      phrase_groups = Enum.group_by(phrase_rows, &elem(&1, 3))
      word_groups = Enum.group_by(word_rows, &elem(&1, 3))

      {slug,
       %{
         phrase_total: map_size(phrase_groups),
         phrase_seen:
           Enum.count(phrase_groups, fn {_key, cards} ->
             Enum.any?(cards, fn row -> elem(row, 4) != :new end)
           end),
         phrase_mature:
           Enum.count(phrase_groups, fn {_key, cards} ->
             Enum.all?(cards, fn row -> elem(row, 4) != :new and elem(row, 5) >= 21 end)
           end),
         word_total: map_size(word_groups),
         word_seen:
           Enum.count(word_groups, fn {_key, cards} ->
             card = Enum.find(cards, &(elem(&1, 2) == :produce))
             card != nil and elem(card, 4) != :new
           end),
         word_mature:
           Enum.count(word_groups, fn {_key, cards} ->
             card = Enum.find(cards, &(elem(&1, 2) == :produce))
             card != nil and elem(card, 4) != :new and elem(card, 5) >= 21
           end),
         skills: skills
       }}
    end)
  end

  def scenario_item_states(profile_id, slug) when is_atom(slug) do
    configured? = Speech.configured?()

    rows =
      Repo.all(
        from c in Card,
          join: s in CardState,
          on: s.card_id == c.id and s.profile_id == ^profile_id,
          where: c.scenario == ^slug and not is_nil(c.item_key),
          select: {c.item_key, c.kind, s.state}
      )
      |> then(fn rows ->
        if configured?, do: rows, else: Enum.reject(rows, fn row -> elem(row, 1) == :speak end)
      end)

    rows
    |> Enum.group_by(&elem(&1, 0))
    |> Map.new(fn {item_key, cards} ->
      total = length(cards)
      seen = Enum.count(cards, fn row -> elem(row, 2) != :new end)

      label =
        cond do
          seen == 0 -> "Neu"
          seen < total -> "Lernen"
          true -> "Wiederholt"
        end

      {item_key, %{seen: seen, total: total, label: label}}
    end)
  end

  defp skill_label(:produce), do: "Produzieren"
  defp skill_label(:speak), do: "Sprechen"
  defp skill_label(:understand), do: "Verstehen"
  defp skill_label(:listen), do: "Hören"

  # CUSTOM CARDS ---------------------------------------------------------------

  def create_card(profile_id, attrs) do
    result =
      Repo.transaction(fn ->
        position = next_custom_position()

        changeset =
          %Card{
            source: :user,
            week: 0,
            kind: :produce,
            position: position,
            profile_id: profile_id
          }
          |> Card.custom_changeset(attrs)

        with {:ok, card} <- Repo.insert(changeset),
             {:ok, _state} <-
               Repo.insert(
                 CardState.changeset(%CardState{}, %{card_id: card.id, profile_id: profile_id})
               ) do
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

  def list_cards(profile_id, filters \\ %{}) when is_map(filters) do
    filters = normalize_filters(filters)
    base = filtered_cards_query(profile_id, filters)
    total = Repo.aggregate(base, :count, :id)
    total_pages = max(ceil(total / @per_page), 1)
    page = filters.page |> max(1) |> min(total_pages)
    offset = (page - 1) * @per_page

    cards =
      base
      |> order_by([c], asc: c.week, asc: c.position, asc: c.id)
      |> limit(@per_page)
      |> offset(^offset)
      |> preload([c, s], state: s)
      |> Repo.all()

    %{cards: cards, total: total, page: page, total_pages: total_pages}
  end

  defp normalize_filters(filters) do
    %{
      q: filters |> Map.get("q", "") |> to_string() |> String.trim(),
      track: parse_track(Map.get(filters, "track", "all")),
      kind: parse_kind(Map.get(filters, "kind", "all")),
      scenario: parse_scenario(Map.get(filters, "scenario", "all")),
      item_type: parse_item_type(Map.get(filters, "item_type", "all")),
      week: parse_week(Map.get(filters, "week", "all")),
      state: parse_state(Map.get(filters, "state", "all")),
      page: parse_page(Map.get(filters, "page", "1"))
    }
  end

  defp filtered_cards_query(profile_id, filters) do
    query =
      from c in Card,
        join: s in CardState,
        on: s.card_id == c.id and s.profile_id == ^profile_id,
        where: c.source == :seed or c.profile_id == ^profile_id

    query
    |> filter_search(filters.q)
    |> filter_track(filters.track)
    |> filter_kind(filters.kind)
    |> filter_scenario(filters.scenario)
    |> filter_item_type(filters.item_type)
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

  defp filter_scenario(query, nil), do: query
  defp filter_scenario(query, scenario), do: from(c in query, where: c.scenario == ^scenario)

  defp filter_item_type(query, nil), do: query

  defp filter_item_type(query, item_type),
    do: from(c in query, where: c.item_type == ^item_type)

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

  defp parse_scenario(value) when is_atom(value),
    do: Map.get(@scenario_strings, Atom.to_string(value))

  defp parse_scenario(value) when is_binary(value), do: Map.get(@scenario_strings, value)
  defp parse_scenario(_), do: nil

  defp parse_item_type(value) when is_atom(value),
    do: Map.get(@item_type_strings, Atom.to_string(value))

  defp parse_item_type(value) when is_binary(value), do: Map.get(@item_type_strings, value)
  defp parse_item_type(_), do: nil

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

  def build_queue(profile_id, now \\ DateTime.utc_now(), opts \\ []) do
    now = DateTime.truncate(now, :second)
    settings = get_settings(profile_id, DateTime.to_date(now))
    today = DateTime.to_date(now)
    day_start = utc_day_start(today)
    day_end = DateTime.add(day_start, @day_seconds, :second)

    remaining =
      max(settings.new_per_day - count_new_introduced(profile_id, day_start, day_end), 0)

    due =
      from(c in Card,
        join: s in CardState,
        on: s.card_id == c.id and s.profile_id == ^profile_id,
        where: s.state in [:learning, :review] and s.due_at <= ^now,
        order_by: [asc: s.due_at, asc: c.id],
        preload: [state: s]
      )
      |> apply_queue_opts(profile_id, opts)
      |> Repo.all()

    new_cards = new_cards(profile_id, settings, remaining, opts)

    due ++ new_cards
  end

  defp new_cards(_profile_id, _settings, remaining, _opts) when remaining <= 0, do: []

  defp new_cards(profile_id, settings, remaining, opts) do
    if opts == [] and mission_scope_active?(profile_id, settings) do
      mission_id = settings.current_mission_id

      personal =
        from(c in Card,
          join: s in CardState,
          on: s.card_id == c.id and s.profile_id == ^profile_id,
          where: s.state == :new and c.source == :user and c.profile_id == ^profile_id,
          order_by: [asc: c.week, asc: c.position, asc: c.id],
          limit: ^remaining,
          preload: [state: s]
        )
        |> apply_queue_opts(profile_id, opts)
        |> Repo.all()

      left = remaining - length(personal)

      mission_cards =
        if left > 0 do
          from(c in Card,
            join: s in CardState,
            on: s.card_id == c.id and s.profile_id == ^profile_id,
            join: mc in MissionCard,
            on: mc.card_id == c.id and mc.mission_id == ^mission_id,
            where: s.state == :new and c.source != :user,
            order_by: [asc: c.week, asc: c.position, asc: c.id],
            limit: ^left,
            preload: [state: s]
          )
          |> apply_queue_opts(profile_id, opts)
          |> Repo.all()
        else
          []
        end

      personal ++ mission_cards
    else
      from(c in Card,
        join: s in CardState,
        on: s.card_id == c.id and s.profile_id == ^profile_id,
        where: s.state == :new,
        order_by: [asc: c.week, asc: c.position, asc: c.id],
        limit: ^remaining,
        preload: [state: s]
      )
      |> apply_queue_opts(profile_id, opts)
      |> Repo.all()
    end
  end

  defp mission_scope_active?(_profile_id, %{current_mission_id: nil}), do: false

  defp mission_scope_active?(profile_id, %{current_mission_id: mission_id}) do
    Repo.exists?(from m in Mission, where: m.id == ^mission_id and m.profile_id == ^profile_id)
  end

  defp apply_queue_opts(query, profile_id, opts) do
    query =
      if Speech.configured?() do
        query
      else
        from(c in query, where: c.kind != :speak)
      end

    query =
      case Keyword.get(opts, :scenario) do
        nil ->
          from(c in query,
            where:
              (c.source == :user and c.profile_id == ^profile_id) or
                c.scenario in ^@active_scenarios
          )

        scenario ->
          from(c in query, where: c.scenario == ^scenario)
      end

    query =
      case Keyword.get(opts, :item_type) do
        nil -> query
        item_type -> from(c in query, where: c.item_type == ^item_type)
      end

    case Keyword.get(opts, :kind) do
      nil -> query
      kind -> from(c in query, where: c.kind == ^kind)
    end
  end

  def review_card(profile_id, card_id, rating, now \\ DateTime.utc_now()) do
    with rating when not is_nil(rating) <- normalize_rating(rating) do
      now = DateTime.truncate(now, :second)

      result =
        Repo.transaction(fn ->
          case Repo.get(Card, card_id) do
            nil ->
              Repo.rollback(:not_found)

            card ->
              case Repo.get_by(CardState, card_id: card.id, profile_id: profile_id) do
                nil -> Repo.rollback(:not_found)
                state -> apply_review(profile_id, card, state, rating, now)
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

  defp apply_review(profile_id, card, state, rating, now) do
    prev_state = state.state
    next = Scheduler.apply(state, rating, now)

    state_attrs =
      next
      |> Map.take([:state, :due_at, :interval_days, :ease, :repetitions, :lapses, :step])
      |> Map.put(:introduced_at, state.introduced_at || now)

    review_attrs = %{
      card_id: card.id,
      profile_id: profile_id,
      rating: Scheduler.rating_value(rating),
      prev_state: prev_state,
      new_state: next.state,
      reviewed_at: now,
      interval_after: next.interval_days
    }

    with {:ok, updated_state} <- state |> CardState.changeset(state_attrs) |> Repo.update(),
         {:ok, _review} <- Repo.insert(Review.changeset(%Review{}, review_attrs)) do
      %{card | state: updated_state}
    else
      {:error, changeset} -> Repo.rollback(changeset)
    end
  end

  defp normalize_rating(rating) when rating in [:again, :hard, :good, :easy], do: rating
  defp normalize_rating(rating) when is_integer(rating), do: Scheduler.rating_from_int(rating)
  defp normalize_rating(_), do: nil

  # DASHBOARD ------------------------------------------------------------------

  def dashboard(profile_id, now \\ DateTime.utc_now()) do
    now = DateTime.truncate(now, :second)
    today = DateTime.to_date(now)
    settings = get_settings(profile_id, today)
    day_start = utc_day_start(today)
    day_end = DateTime.add(day_start, @day_seconds, :second)
    configured? = Speech.configured?()

    day = max(Date.diff(today, settings.start_date) + 1, 1)

    rows =
      Repo.all(
        from c in Card,
          join: s in CardState,
          on: s.card_id == c.id and s.profile_id == ^profile_id,
          where:
            (c.source == :user and c.profile_id == ^profile_id) or
              c.scenario in ^@active_scenarios,
          select: {c.source, c.kind, s.state, s.interval_days, s.due_at}
      )
      |> then(fn rows ->
        if configured?, do: rows, else: Enum.reject(rows, fn row -> elem(row, 1) == :speak end)
      end)

    review_rows =
      Repo.all(
        from r in Review,
          join: c in Card,
          on: c.id == r.card_id,
          where:
            r.profile_id == ^profile_id and
              ((c.source == :user and c.profile_id == ^profile_id) or
                 c.scenario in ^@active_scenarios),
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

    new_available =
      Enum.count(rows, fn {_source, _kind, state, _interval, _due} -> state == :new end)

    seed_rows = Enum.filter(rows, fn {source, _, _, _, _} -> source == :seed end)
    seed_seen_rows = Enum.reject(seed_rows, fn {_, _, state, _, _} -> state == :new end)
    seed_mature = Enum.count(seed_seen_rows, fn {_, _, _, interval, _} -> interval >= 21 end)
    custom_rows = Enum.filter(rows, fn {source, _, _, _, _} -> source == :user end)
    custom_seen = Enum.count(custom_rows, fn {_, _, state, _, _} -> state != :new end)

    progress = scenario_progress(profile_id)

    scenarios =
      for slug <- @active_scenarios do
        prog = Map.get(progress, slug, empty_scenario_progress())

        title =
          case Seed.get_scenario(Atom.to_string(slug)) do
            nil -> Atom.to_string(slug)
            data -> data["title"]
          end

        %{
          slug: slug,
          title: title,
          phrase_seen: prog.phrase_seen,
          phrase_total: prog.phrase_total,
          phrase_mature: prog.phrase_mature,
          word_seen: prog.word_seen,
          word_total: prog.word_total,
          word_mature: prog.word_mature,
          skills: prog.skills
        }
      end

    learning_due = count_due(rows, :learning, now)
    review_due = count_due(rows, :review, now)

    due_times =
      for {_source, _kind, state, _interval, %DateTime{} = due} <- rows,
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
      scenarios: scenarios,
      forecast: build_forecast(due_times, today),
      activity: activity
    }
  end

  defp empty_scenario_progress do
    %{
      phrase_seen: 0,
      phrase_total: 0,
      phrase_mature: 0,
      word_seen: 0,
      word_total: 0,
      word_mature: 0,
      skills: []
    }
  end

  defp count_due(rows, state, now) do
    Enum.count(rows, fn {_source, _kind, row_state, _interval, due} ->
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

  defp count_new_introduced(profile_id, day_start, day_end) do
    query =
      from(r in Review,
        join: c in Card,
        on: c.id == r.card_id,
        where:
          r.profile_id == ^profile_id and r.prev_state == :new and r.reviewed_at >= ^day_start and
            r.reviewed_at < ^day_end and
            ((c.source == :user and c.profile_id == ^profile_id) or
               c.scenario in ^@active_scenarios)
      )

    query =
      if Speech.configured?() do
        query
      else
        from([r, c] in query, where: c.kind != :speak)
      end

    Repo.one(from([r, _c] in query, select: count(r.id)))
  end

  defp utc_day_start(date), do: DateTime.new!(date, ~T[00:00:00], "Etc/UTC")
end
