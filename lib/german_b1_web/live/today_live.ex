defmodule GermanB1Web.TodayLive do
  use GermanB1Web, :live_view

  alias GermanB1.{InputIdeas, Missions, Study, Uploads}
  alias GermanB1.Missions.Mission

  @default_capture_form %{"prompt" => "", "answer" => ""}

  @impl true
  def mount(_params, _session, socket) do
    profile_id = socket.assigns.current_profile.id
    Missions.seed_for_profile(profile_id)

    {:ok,
     socket
     |> allow_upload(:image,
       accept: ~w(.jpg .jpeg .png .webp),
       max_entries: 1,
       max_file_size: 5_000_000
     )
     |> assign(:page_title, "Heute")
     |> assign(:capture_form, @default_capture_form)
     |> assign(:capture_errors, %{})
     |> reload()}
  end

  @impl true
  def handle_event("save_settings", %{"new_per_day" => value}, socket) do
    case Study.update_settings(socket.assigns.current_profile.id, %{"new_per_day" => value}) do
      {:ok, _setting} ->
        {:noreply, socket |> put_flash(:info, "Einstellungen gespeichert.") |> reload()}

      {:error, changeset} ->
        {:noreply, put_flash(socket, :error, settings_error(changeset))}
    end
  end

  def handle_event("validate_capture", %{"capture" => params}, socket) when is_map(params) do
    form = Map.merge(socket.assigns.capture_form, Map.take(params, ["prompt", "answer"]))
    {:noreply, assign(socket, :capture_form, form)}
  end

  def handle_event("validate_capture", _params, socket), do: {:noreply, socket}

  def handle_event("capture", %{"capture" => params}, socket) when is_map(params) do
    profile_id = socket.assigns.current_profile.id
    params = Map.take(params, ["prompt", "answer"])
    {socket, image_path, upload_error} = consume_capture_image(socket)

    attrs =
      params
      |> Map.put("track", "alltag")
      |> then(fn attrs ->
        if image_path, do: Map.put(attrs, "image_path", image_path), else: attrs
      end)

    case Study.create_card(profile_id, attrs) do
      {:ok, card} ->
        case socket.assigns.overview.current do
          %Mission{id: mission_id} -> Missions.add_card(profile_id, mission_id, card.id, :user)
          _ -> :ok
        end

        socket =
          if upload_error do
            put_flash(socket, :error, upload_flash_message(upload_error))
          else
            put_flash(socket, :info, "Karte gespeichert.")
          end

        {:noreply,
         socket
         |> assign(:capture_form, @default_capture_form)
         |> assign(:capture_errors, %{})
         |> reload()}

      {:error, changeset} ->
        {:noreply,
         socket
         |> assign(:capture_form, Map.merge(@default_capture_form, params))
         |> assign(:capture_errors, capture_errors(changeset))}
    end
  end

  def handle_event("capture", _params, socket), do: {:noreply, socket}

  defp consume_capture_image(socket) do
    config = socket.assigns.uploads.image
    entries = config.entries

    case Enum.find(entries, &(not &1.valid? or not &1.done?)) do
      %{} = entry ->
        reason =
          case Phoenix.Component.upload_errors(config, entry) do
            [reason | _] -> reason
            [] -> :upload_failed
          end

        {reject_entries(socket, entries), nil, reason}

      nil ->
        results =
          consume_uploaded_entries(socket, :image, fn %{path: path}, entry ->
            {:ok, Uploads.store(path, entry.client_name)}
          end)

        case results do
          [{:ok, filename}] -> {socket, filename, nil}
          [{:error, reason}] -> {socket, nil, reason}
          [] -> {socket, nil, nil}
        end
    end
  end

  defp reject_entries(socket, entries) do
    socket =
      Enum.reduce(entries, socket, fn entry, sock ->
        cancel_upload(sock, :image, entry.ref)
      end)

    case socket.assigns.uploads.image.entries do
      [] ->
        socket

      remaining ->
        Phoenix.LiveView.Upload.drop_upload_entries(
          socket,
          socket.assigns.uploads.image,
          Enum.map(remaining, & &1.ref)
        )
    end
  end

  defp upload_flash_message(reason) do
    "Bild konnte nicht gespeichert werden — Karte wurde ohne Bild gespeichert. " <>
      upload_error_message(reason)
  end

  defp upload_error_message(:too_large), do: "Das Bild ist zu groß (höchstens 5 MB)."

  defp upload_error_message(reason) when reason in [:not_accepted, :invalid_type],
    do: "Bitte ein Bild als JPG, PNG oder WebP wählen."

  defp upload_error_message(_reason), do: "Erlaubt sind JPG, PNG oder WebP bis 5 MB."

  defp reload(socket) do
    profile_id = socket.assigns.current_profile.id
    dashboard = Study.dashboard(profile_id)
    overview = Missions.overview(profile_id)

    current_progress =
      if overview.current do
        Missions.progress(profile_id, overview.current.id)
      else
        nil
      end

    assign(socket,
      dashboard: dashboard,
      overview: overview,
      current_progress: current_progress,
      input_tip: InputIdeas.tip(Date.utc_today())
    )
  end

  defp settings_error(%Ecto.Changeset{errors: [_ | _]}) do
    "Einstellungen konnten nicht gespeichert werden: Bitte eine Zahl von 0 bis 50 eingeben."
  end

  defp settings_error(_changeset) do
    "Einstellungen konnten nicht gespeichert werden."
  end

  defp capture_errors(changeset) do
    Enum.reduce(changeset.errors, %{}, fn {field, {message, opts}}, acc ->
      text = capture_error_text(field, message, opts)
      Map.update(acc, Atom.to_string(field), [text], &[text | &1])
    end)
  end

  defp capture_error_text(:prompt, "can't be blank", _opts), do: "Bitte einen Prompt angeben."
  defp capture_error_text(:answer, "can't be blank", _opts), do: "Bitte eine Antwort angeben."

  defp capture_error_text(:prompt, "should be at most %{count} character(s)", opts),
    do: "Der Prompt darf höchstens #{opts[:count]} Zeichen lang sein."

  defp capture_error_text(:answer, "should be at most %{count} character(s)", opts),
    do: "Die Antwort darf höchstens #{opts[:count]} Zeichen lang sein."

  defp capture_error_text(_field, _message, _opts), do: "Bitte Eingabe prüfen."

  defp field_error(errors, field), do: errors |> Map.get(field, []) |> List.first()

  defp deadline_text(nil), do: nil
  defp deadline_text(days) when days < 0, do: "Behörde: überfällig"
  defp deadline_text(0), do: "Behörde: heute"
  defp deadline_text(days), do: "Behörde in #{days} Tagen"

  defp ready?(dashboard), do: dashboard.due_reviews == 0 and dashboard.new_left == 0

  defp format_date(date), do: Calendar.strftime(date, "%d.%m.%Y")
end
