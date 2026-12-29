defmodule GermanB1Web.MissionsLive do
  use GermanB1Web, :live_view

  alias GermanB1.Missions

  @default_form %{"title" => "", "situation" => ""}

  @arc_labels %{
    "start" => "Start",
    "travel" => "Reisen",
    "work" => "Arbeit",
    "behoerde" => "Behörde",
    "custom" => "Eigene"
  }

  @impl true
  def mount(_params, _session, socket) do
    {:ok,
     socket
     |> assign(:page_title, "Missionen")
     |> assign(:form, @default_form)
     |> assign(:form_errors, %{})
     |> reload()}
  end

  @impl true
  def handle_event("create", %{"mission" => params}, socket) when is_map(params) do
    profile_id = socket.assigns.current_profile.id
    params = Map.take(params, ["title", "situation"])

    case Missions.create_mission(profile_id, params) do
      {:ok, _mission} ->
        {:noreply,
         socket
         |> put_flash(:info, "Mission angelegt.")
         |> assign(:form, @default_form)
         |> assign(:form_errors, %{})
         |> reload()}

      {:error, changeset} ->
        {:noreply,
         socket
         |> assign(:form, Map.merge(@default_form, params))
         |> assign(:form_errors, form_errors(changeset))}
    end
  end

  def handle_event("create", _params, socket), do: {:noreply, socket}

  def handle_event(event, %{"id" => id}, socket)
      when event in ["set_current", "complete", "reopen"] do
    profile_id = socket.assigns.current_profile.id

    with {:ok, mission_id} <- parse_id(id),
         {:ok, _mission} <- apply_mission_action(event, profile_id, mission_id) do
      {:noreply, reload(socket)}
    else
      _error -> {:noreply, put_flash(socket, :error, "Mission nicht gefunden.")}
    end
  end

  def handle_event(event, _params, socket)
      when event in ["set_current", "complete", "reopen"],
      do: {:noreply, socket}

  def handle_event("set_target", %{"mission_id" => id, "date" => date}, socket),
    do: handle_set_target(id, date, socket)

  def handle_event("set_target", %{"id" => id, "date" => date}, socket),
    do: handle_set_target(id, date, socket)

  def handle_event("set_target", _params, socket), do: {:noreply, socket}

  defp handle_set_target(id, date, socket) do
    profile_id = socket.assigns.current_profile.id
    date = date |> to_string() |> String.trim()

    with {:ok, mission_id} <- parse_id(id),
         {:ok, _mission} <-
           Missions.update_mission(profile_id, mission_id, %{"target_date" => date}) do
      {:noreply, socket |> put_flash(:info, "Datum gespeichert.") |> reload()}
    else
      {:error, %Ecto.Changeset{} = changeset} ->
        message =
          if Keyword.has_key?(changeset.errors, :target_date),
            do: "Bitte ein gültiges Datum angeben.",
            else: "Mission konnte nicht gespeichert werden."

        {:noreply, socket |> put_flash(:error, message) |> reload()}

      _error ->
        {:noreply, put_flash(socket, :error, "Mission nicht gefunden.")}
    end
  end

  defp apply_mission_action("set_current", profile_id, mission_id),
    do: Missions.set_current(profile_id, mission_id)

  defp apply_mission_action("complete", profile_id, mission_id),
    do: Missions.complete(profile_id, mission_id)

  defp apply_mission_action("reopen", profile_id, mission_id),
    do: Missions.reopen(profile_id, mission_id)

  defp parse_id(id) when is_integer(id), do: {:ok, id}

  defp parse_id(id) when is_binary(id) do
    case Integer.parse(id) do
      {int, ""} -> {:ok, int}
      _ -> :error
    end
  end

  defp parse_id(_id), do: :error

  defp reload(socket) do
    profile_id = socket.assigns.current_profile.id
    Missions.seed_for_profile(profile_id)
    missions = Missions.list_missions(profile_id)
    overview = Missions.overview(profile_id)

    progress =
      Map.new(missions, fn mission -> {mission.id, Missions.progress(profile_id, mission.id)} end)

    assign(socket, missions: missions, overview: overview, progress: progress)
  end

  defp form_errors(changeset) do
    Enum.reduce(changeset.errors, %{}, fn {field, {message, opts}}, acc ->
      text = error_text(field, message, opts)
      Map.update(acc, Atom.to_string(field), [text], &[text | &1])
    end)
  end

  defp error_text(:title, "can't be blank", _opts), do: "Bitte einen Titel angeben."

  defp error_text(:title, "should be at most %{count} character(s)", opts),
    do: "Der Titel darf höchstens #{opts[:count]} Zeichen lang sein."

  defp error_text(:situation, "can't be blank", _opts), do: "Bitte eine Situation angeben."

  defp error_text(:situation, "should be at most %{count} character(s)", opts),
    do: "Die Situation darf höchstens #{opts[:count]} Zeichen lang sein."

  defp error_text(_field, _message, _opts), do: "Bitte Eingabe prüfen."

  defp field_error(errors, field), do: errors |> Map.get(field, []) |> List.first()

  defp arc_label(arc), do: Map.get(@arc_labels, arc, arc)

  defp countdown_text(mission) do
    case Missions.days_until(mission, Date.utc_today()) do
      nil -> nil
      days when days < 0 -> "überfällig"
      0 -> "heute"
      days -> "noch #{days} Tage"
    end
  end

  defp format_date(%Date{} = date), do: Calendar.strftime(date, "%d.%m.%Y")
  defp format_date(_), do: ""
end
