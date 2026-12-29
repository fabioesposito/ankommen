defmodule GermanB1Web.MissionLive do
  use GermanB1Web, :live_view

  alias GermanB1.Missions
  alias GermanB1.Missions.Mission

  @arc_labels %{
    "start" => "Start",
    "travel" => "Reisen",
    "work" => "Arbeit",
    "behoerde" => "Behörde",
    "custom" => "Eigene"
  }

  @scenario_titles %{
    "nachbarn" => "Nachbarn & Hund",
    "alltag" => "Restaurant, Café & Hotel",
    "behoerde" => "Bürgeramt & Ausländerbehörde",
    "arbeit" => "Fintech-Team"
  }

  @impl true
  def mount(%{"id" => id}, _session, socket) do
    profile_id = socket.assigns.current_profile.id

    with {:ok, mission_id} <- parse_id(id),
         %Mission{} = mission <- Missions.get_mission(profile_id, mission_id) do
      {:ok,
       socket
       |> assign(:page_title, mission.title)
       |> assign(:mission_id, mission.id)
       |> assign(:not_found, false)
       |> assign(:search, "")
       |> assign(:form, form_for(mission))
       |> assign(:form_errors, %{})
       |> assign(:checklist_error, nil)
       |> assign_mission(mission)}
    else
      _error ->
        {:ok,
         socket
         |> assign(:page_title, "Mission")
         |> assign(:mission_id, nil)
         |> assign(:not_found, true)
         |> assign(:mission, nil)
         |> assign(:mission_cards, [])
         |> assign(:available, [])
         |> assign(:progress, %{seen: 0, total: 0})
         |> assign(:search, "")
         |> assign(:form, %{})
         |> assign(:form_errors, %{})
         |> assign(:checklist_error, nil)}
    end
  end

  @impl true
  def handle_event("save_mission", %{"mission" => params}, socket) when is_map(params) do
    if socket.assigns.not_found do
      {:noreply, socket}
    else
      profile_id = socket.assigns.current_profile.id
      params = Map.take(params, ["title", "situation", "target_date"])

      case Missions.update_mission(profile_id, socket.assigns.mission_id, params) do
        {:ok, mission} ->
          {:noreply,
           socket
           |> assign(:form, form_for(mission))
           |> assign(:form_errors, %{})
           |> put_flash(:info, "Mission gespeichert.")
           |> assign_mission(mission)}

        {:error, %Ecto.Changeset{} = changeset} ->
          {:noreply,
           socket
           |> assign(:form, Map.merge(socket.assigns.form, params))
           |> assign(:form_errors, form_errors(changeset))}
      end
    end
  end

  def handle_event("save_mission", _params, socket), do: {:noreply, socket}

  def handle_event("add_checklist", %{"label" => label}, socket) do
    if socket.assigns.not_found do
      {:noreply, socket}
    else
      profile_id = socket.assigns.current_profile.id

      case Missions.add_checklist_item(profile_id, socket.assigns.mission_id, to_string(label)) do
        {:ok, _item} ->
          {:noreply,
           socket
           |> assign(:checklist_error, nil)
           |> put_flash(:info, "Punkt hinzugefügt.")
           |> reload_mission()}

        {:error, %Ecto.Changeset{}} ->
          {:noreply, assign(socket, :checklist_error, "Bitte einen Punkt angeben.")}

        {:error, :not_found} ->
          {:noreply, put_flash(socket, :error, "Mission nicht gefunden.")}
      end
    end
  end

  def handle_event("add_checklist", _params, socket), do: {:noreply, socket}

  def handle_event(event, %{"id" => id}, socket)
      when event in ["toggle_checklist", "delete_checklist"] do
    if socket.assigns.not_found do
      {:noreply, socket}
    else
      profile_id = socket.assigns.current_profile.id
      mission_id = socket.assigns.mission_id

      result =
        with {:ok, item_id} <- parse_id(id) do
          case event do
            "toggle_checklist" ->
              Missions.toggle_checklist_item(profile_id, mission_id, item_id)

            "delete_checklist" ->
              Missions.delete_checklist_item(profile_id, mission_id, item_id)
              {:ok, nil}
          end
        else
          :error -> {:error, :not_found}
        end

      case result do
        {:ok, _item} -> {:noreply, reload_mission(socket)}
        {:error, _reason} -> {:noreply, put_flash(socket, :error, "Punkt nicht gefunden.")}
      end
    end
  end

  def handle_event(event, _params, socket)
      when event in ["toggle_checklist", "delete_checklist"],
      do: {:noreply, socket}

  def handle_event("search", %{"q" => q}, socket) do
    if socket.assigns.not_found do
      {:noreply, socket}
    else
      search = q |> to_string() |> String.trim()
      profile_id = socket.assigns.current_profile.id

      available = Missions.available_cards(profile_id, socket.assigns.mission_id, search)
      {:noreply, assign(socket, search: search, available: available)}
    end
  end

  def handle_event("search", _params, socket), do: {:noreply, socket}

  def handle_event("add_card", %{"id" => id}, socket) do
    if socket.assigns.not_found do
      {:noreply, socket}
    else
      profile_id = socket.assigns.current_profile.id
      mission_id = socket.assigns.mission_id

      with {:ok, card_id} <- parse_id(id),
           {:ok, _mission_card} <- Missions.add_card(profile_id, mission_id, card_id, :user) do
        {:noreply, socket |> put_flash(:info, "Karte hinzugefügt.") |> reload_mission()}
      else
        _error -> {:noreply, put_flash(socket, :error, "Karte konnte nicht hinzugefügt werden.")}
      end
    end
  end

  def handle_event("add_card", _params, socket), do: {:noreply, socket}

  def handle_event("remove_card", %{"id" => id}, socket) do
    if socket.assigns.not_found do
      {:noreply, socket}
    else
      profile_id = socket.assigns.current_profile.id
      mission_id = socket.assigns.mission_id

      with {:ok, card_id} <- parse_id(id) do
        Missions.remove_card(profile_id, mission_id, card_id)
        {:noreply, socket |> put_flash(:info, "Karte entfernt.") |> reload_mission()}
      else
        :error -> {:noreply, put_flash(socket, :error, "Karte nicht gefunden.")}
      end
    end
  end

  def handle_event("remove_card", _params, socket), do: {:noreply, socket}

  defp assign_mission(socket, mission) do
    profile_id = socket.assigns.current_profile.id

    assign(socket,
      mission: mission,
      mission_cards: Missions.mission_card_list(profile_id, mission.id),
      available: Missions.available_cards(profile_id, mission.id, socket.assigns.search),
      progress: Missions.progress(profile_id, mission.id)
    )
  end

  defp reload_mission(socket) do
    profile_id = socket.assigns.current_profile.id

    case Missions.get_mission(profile_id, socket.assigns.mission_id) do
      %Mission{} = mission -> assign_mission(socket, mission)
      nil -> assign(socket, mission: nil)
    end
  end

  defp form_for(mission) do
    %{
      "title" => mission.title || "",
      "situation" => mission.situation || "",
      "target_date" => (mission.target_date && Date.to_iso8601(mission.target_date)) || ""
    }
  end

  defp parse_id(id) when is_integer(id), do: {:ok, id}

  defp parse_id(id) when is_binary(id) do
    case Integer.parse(id) do
      {int, ""} -> {:ok, int}
      _ -> :error
    end
  end

  defp parse_id(_id), do: :error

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

  defp error_text(:target_date, _message, _opts), do: "Bitte ein gültiges Datum angeben."
  defp error_text(_field, _message, _opts), do: "Bitte Eingabe prüfen."

  defp field_error(errors, field), do: errors |> Map.get(field, []) |> List.first()

  defp arc_label(arc), do: Map.get(@arc_labels, arc, arc)

  defp scenario_title(scenario) do
    slug = Atom.to_string(scenario)
    Map.get(@scenario_titles, slug, slug)
  end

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
