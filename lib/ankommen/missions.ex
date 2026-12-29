defmodule Ankommen.Missions do
  @moduledoc "Per-profile missions: weekly real-life situations linked to cards and checklists."

  import Ecto.Query

  alias Ankommen.{MissionSeed, Repo}
  alias Ankommen.Missions.{ChecklistItem, Mission, MissionCard}
  alias Ankommen.Profiles.Profile
  alias Ankommen.Study.{Card, CardState, Setting}

  @active_scenarios [:nachbarn, :alltag, :behoerde, :arbeit]
  @deadline_seed_key "behoerde-deadline"
  @deadline_focus_days 42

  # LIST / GET -----------------------------------------------------------------

  def list_missions(profile_id) do
    from(m in Mission, where: m.profile_id == ^profile_id, order_by: [asc: m.position, asc: m.id])
    |> Repo.all()
    |> preload_mission()
  end

  def get_mission(profile_id, id) when is_integer(id) do
    from(m in Mission, where: m.profile_id == ^profile_id and m.id == ^id)
    |> Repo.one()
    |> case do
      nil -> nil
      mission -> preload_mission(mission)
    end
  end

  def get_mission(_profile_id, _id), do: nil

  def current_mission(profile_id) do
    case Repo.get_by(Setting, profile_id: profile_id) do
      %Setting{current_mission_id: nil} -> nil
      %Setting{current_mission_id: id} -> get_mission(profile_id, id)
      nil -> nil
    end
  end

  def set_current(profile_id, mission_id) do
    case get_mission(profile_id, mission_id) do
      nil ->
        {:error, :not_found}

      mission ->
        setting = ensure_setting(profile_id)
        Repo.update!(Ecto.Changeset.change(setting, current_mission_id: mission.id))
        {:ok, mission}
    end
  end

  # CREATE / UPDATE ------------------------------------------------------------

  def create_mission(profile_id, attrs) do
    attrs = stringify(attrs)
    position = next_position(profile_id)

    changeset =
      %Mission{
        profile_id: profile_id,
        arc: "custom",
        position: position,
        scenario: nil
      }
      |> Mission.changeset(Map.take(attrs, ["title", "situation"]))

    with {:ok, mission} <- Repo.insert(changeset) do
      {:ok, Repo.preload(mission, mission_cards: [], checklist_items: [])}
    end
  end

  def update_mission(profile_id, mission_id, attrs) do
    case get_mission(profile_id, mission_id) do
      nil ->
        {:error, :not_found}

      mission ->
        attrs = stringify(attrs)

        case parse_date_attrs(attrs) do
          {:ok, date_attrs} ->
            changes =
              attrs |> Map.take(["title", "situation", "coach_prompt"]) |> Map.merge(date_attrs)

            mission
            |> Mission.changeset(changes)
            |> Repo.update()
            |> case do
              {:ok, updated} -> {:ok, preload_mission(updated)}
              {:error, changeset} -> {:error, changeset}
            end

          :error ->
            changeset =
              mission
              |> Ecto.Changeset.change()
              |> Ecto.Changeset.add_error(:target_date, "is invalid")

            {:error, changeset}
        end
    end
  end

  # CARDS ----------------------------------------------------------------------

  def add_card(profile_id, mission_id, card_id, source \\ :user) do
    with %Mission{} = mission <- get_mission(profile_id, mission_id),
         %Card{} = card <- visible_card(profile_id, card_id) do
      changeset =
        %MissionCard{mission_id: mission.id, source: source}
        |> MissionCard.changeset(%{card_id: card.id})

      Repo.insert(changeset)
    else
      nil -> {:error, :not_found}
    end
  end

  def remove_card(profile_id, mission_id, card_id) do
    with %Mission{} = mission <- get_mission(profile_id, mission_id) do
      Repo.delete_all(
        from mc in MissionCard, where: mc.mission_id == ^mission.id and mc.card_id == ^card_id
      )

      :ok
    else
      nil -> :ok
    end
  end

  def mission_card_list(profile_id, mission_id) do
    case get_mission(profile_id, mission_id) do
      nil ->
        []

      mission ->
        Repo.all(
          from c in Card,
            join: mc in MissionCard,
            on: mc.card_id == c.id and mc.mission_id == ^mission.id,
            join: s in CardState,
            on: s.card_id == c.id and s.profile_id == ^profile_id,
            order_by: [asc: c.week, asc: c.position, asc: c.id],
            preload: [state: s]
        )
    end
  end

  def available_cards(profile_id, mission_id, q \\ "", limit \\ 20) do
    case get_mission(profile_id, mission_id) do
      nil ->
        []

      mission ->
        query =
          from c in Card,
            where: c.kind == :produce,
            where:
              (c.source == :seed and c.scenario in ^@active_scenarios) or
                (c.source == :user and c.profile_id == ^profile_id),
            where:
              c.id not in subquery(
                from mc in MissionCard,
                  where: mc.mission_id == ^mission.id,
                  select: mc.card_id
              ),
            order_by: [asc: c.week, asc: c.position, asc: c.id],
            limit: ^limit

        query
        |> filter_available_query(q)
        |> Repo.all()
    end
  end

  def progress(profile_id, mission_id) do
    case get_mission(profile_id, mission_id) do
      nil ->
        %{seen: 0, total: 0}

      mission ->
        rows =
          Repo.all(
            from s in CardState,
              join: mc in MissionCard,
              on: mc.card_id == s.card_id and mc.mission_id == ^mission.id,
              where: s.profile_id == ^profile_id,
              select: s.state
          )

        %{seen: Enum.count(rows, &(&1 != :new)), total: length(rows)}
    end
  end

  # CHECKLIST ------------------------------------------------------------------

  def add_checklist_item(profile_id, mission_id, label) do
    case get_mission(profile_id, mission_id) do
      nil ->
        {:error, :not_found}

      mission ->
        position =
          (Repo.one(
             from c in ChecklistItem,
               where: c.mission_id == ^mission.id,
               select: max(c.position)
           ) || -1) + 1

        %ChecklistItem{mission_id: mission.id, position: position}
        |> ChecklistItem.changeset(%{label: label})
        |> Repo.insert()
    end
  end

  def toggle_checklist_item(profile_id, mission_id, item_id) do
    with %Mission{} = mission <- get_mission(profile_id, mission_id),
         %ChecklistItem{} = item <- checklist_item(mission.id, item_id) do
      item
      |> Ecto.Changeset.change(done: !item.done)
      |> Repo.update()
    else
      nil -> {:error, :not_found}
    end
  end

  def delete_checklist_item(profile_id, mission_id, item_id) do
    case get_mission(profile_id, mission_id) do
      nil ->
        :ok

      mission ->
        Repo.delete_all(
          from c in ChecklistItem, where: c.id == ^item_id and c.mission_id == ^mission.id
        )

        :ok
    end
  end

  # SEED SYNC AND ARC ----------------------------------------------------------

  def seed_for_profile(profile_id, templates \\ MissionSeed.load()) do
    Repo.transaction(fn ->
      setting = ensure_setting(profile_id)
      Enum.each(templates, &sync_template(profile_id, &1, setting))
      setting = Repo.get_by!(Setting, profile_id: profile_id)

      if is_nil(setting.current_mission_id) do
        case suggested_mission(profile_id, Date.utc_today()) do
          %Mission{id: id} ->
            Repo.update!(Ecto.Changeset.change(setting, current_mission_id: id))

          nil ->
            :ok
        end
      end
    end)

    :ok
  end

  def seed_all do
    Enum.each(
      Repo.all(from p in Profile, select: p.id),
      &seed_for_profile/1
    )

    :ok
  end

  def suggested_mission(profile_id, today \\ Date.utc_today()) do
    missions =
      Repo.all(
        from m in Mission,
          where: m.profile_id == ^profile_id and is_nil(m.done_at) and not is_nil(m.seed_key),
          order_by: [asc: m.position, asc: m.id]
      )

    deadline = deadline_mission(profile_id)

    behoerde_soon? =
      deadline != nil and deadline.target_date != nil and
        days_until(deadline, today) <= @deadline_focus_days

    candidates =
      if behoerde_soon? do
        Enum.filter(missions, &(&1.arc == "behoerde"))
      else
        Enum.filter(missions, &(&1.arc != "behoerde"))
      end

    case List.first(candidates) do
      nil -> nil
      mission -> preload_mission(mission)
    end
  end

  def deadline_mission(profile_id) do
    from(m in Mission, where: m.profile_id == ^profile_id and m.seed_key == @deadline_seed_key)
    |> Repo.one()
    |> case do
      nil -> nil
      mission -> preload_mission(mission)
    end
  end

  def days_until(nil, _today), do: nil
  def days_until(%Mission{target_date: nil}, _today), do: nil
  def days_until(%Mission{target_date: date}, today), do: Date.diff(date, today)

  def overview(profile_id, today \\ Date.utc_today()) do
    deadline = deadline_mission(profile_id)

    %{
      current: current_mission(profile_id),
      suggested: suggested_mission(profile_id, today),
      deadline: deadline,
      deadline_days: days_until(deadline, today)
    }
  end

  def complete(profile_id, mission_id, now \\ DateTime.utc_now()) do
    case get_mission(profile_id, mission_id) do
      nil ->
        {:error, :not_found}

      mission ->
        now = DateTime.truncate(now, :second)

        result =
          Repo.transaction(fn ->
            {:ok, updated} =
              mission
              |> Ecto.Changeset.change(done_at: now)
              |> Repo.update()

            setting = ensure_setting(profile_id)

            if setting.current_mission_id == mission.id do
              next = suggested_mission(profile_id, DateTime.to_date(now))
              Repo.update!(Ecto.Changeset.change(setting, current_mission_id: next && next.id))
            end

            updated
          end)

        with {:ok, updated} <- result, do: {:ok, preload_mission(updated)}
    end
  end

  def reopen(profile_id, mission_id) do
    case get_mission(profile_id, mission_id) do
      nil ->
        {:error, :not_found}

      mission ->
        mission
        |> Ecto.Changeset.change(done_at: nil)
        |> Repo.update()
        |> case do
          {:ok, updated} -> {:ok, preload_mission(updated)}
          {:error, changeset} -> {:error, changeset}
        end
    end
  end

  # HELPERS --------------------------------------------------------------------

  defp sync_template(profile_id, template, setting) do
    card_ids =
      Repo.all(
        from c in Card,
          where: c.source == :seed and c.item_key in ^template["item_keys"],
          select: c.id
      )
      |> MapSet.new()

    case Repo.get_by(Mission, profile_id: profile_id, seed_key: template["seed_key"]) do
      nil ->
        if MapSet.size(card_ids) > 0 do
          attrs = %{
            profile_id: profile_id,
            seed_key: template["seed_key"],
            title: template["title"],
            situation: template["situation"],
            scenario: template["scenario"],
            arc: template["arc"],
            position: template["position"],
            coach_prompt: template["coach_prompt"],
            target_date:
              if(template["deadline"], do: Date.shift(setting.start_date, month: 6), else: nil)
          }

          mission =
            Repo.insert!(Mission.changeset(%Mission{}, attrs))

          template["checklist"]
          |> Enum.with_index()
          |> Enum.each(fn {label, index} ->
            Repo.insert!(
              ChecklistItem.changeset(%ChecklistItem{mission_id: mission.id, position: index}, %{
                label: label
              })
            )
          end)

          insert_seed_links(mission.id, card_ids, MapSet.new())
        end

      mission ->
        existing_links =
          Repo.all(from mc in MissionCard, where: mc.mission_id == ^mission.id)

        stale_seed_ids =
          existing_links
          |> Enum.filter(&(&1.source == :seed and not MapSet.member?(card_ids, &1.card_id)))
          |> Enum.map(& &1.id)

        if stale_seed_ids != [] do
          Repo.delete_all(from mc in MissionCard, where: mc.id in ^stale_seed_ids)
        end

        linked_ids =
          existing_links
          |> Enum.reject(&(&1.id in stale_seed_ids))
          |> MapSet.new(& &1.card_id)

        insert_seed_links(mission.id, card_ids, linked_ids)
    end

    :ok
  end

  defp insert_seed_links(mission_id, card_ids, existing_ids) do
    card_ids
    |> MapSet.difference(existing_ids)
    |> Enum.each(fn card_id ->
      Repo.insert!(%MissionCard{mission_id: mission_id, card_id: card_id, source: :seed})
    end)
  end

  defp preload_mission(mission) do
    Repo.preload(mission,
      mission_cards: from(mc in MissionCard, order_by: mc.id),
      checklist_items: from(c in ChecklistItem, order_by: [asc: c.position, asc: c.id])
    )
  end

  defp ensure_setting(profile_id) do
    Repo.get_by(Setting, profile_id: profile_id) ||
      Repo.insert!(%Setting{
        profile_id: profile_id,
        new_per_day: 6,
        start_date: Date.utc_today()
      })
  end

  defp visible_card(profile_id, card_id) do
    case Repo.get(Card, card_id) do
      nil -> nil
      %Card{source: :seed} = card -> card
      %Card{source: :user, profile_id: ^profile_id} = card -> card
      _ -> nil
    end
  end

  defp checklist_item(mission_id, item_id) do
    Repo.get_by(ChecklistItem, id: item_id, mission_id: mission_id)
  end

  defp next_position(profile_id) do
    (Repo.one(
       from m in Mission,
         where: m.profile_id == ^profile_id,
         select: max(m.position)
     ) || -1) + 1
  end

  defp parse_date_attrs(%{"target_date" => value}) do
    case normalize_date(value) do
      {:ok, date} -> {:ok, %{"target_date" => date}}
      :error -> :error
    end
  end

  defp parse_date_attrs(_attrs), do: {:ok, %{}}

  defp normalize_date(nil), do: {:ok, nil}
  defp normalize_date(""), do: {:ok, nil}
  defp normalize_date(%Date{} = date), do: {:ok, date}

  defp normalize_date(value) when is_binary(value) do
    case Date.from_iso8601(String.trim(value)) do
      {:ok, date} -> {:ok, date}
      _ -> :error
    end
  end

  defp normalize_date(_), do: :error

  defp stringify(attrs) when is_map(attrs) do
    Map.new(attrs, fn {key, value} -> {to_string(key), value} end)
  end

  defp filter_available_query(query, q) do
    q = q |> to_string() |> String.trim()

    if q == "" do
      query
    else
      pattern = "%" <> q <> "%"

      from c in query,
        where: like(c.prompt, ^pattern) or like(c.answer, ^pattern) or like(c.example, ^pattern)
    end
  end
end
