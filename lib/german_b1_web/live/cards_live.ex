defmodule GermanB1Web.CardsLive do
  use GermanB1Web, :live_view

  alias GermanB1.{Curriculum, Seed, Study}

  @default_filters %{
    "q" => "",
    "track" => "all",
    "kind" => "all",
    "scenario" => "all",
    "item_type" => "all",
    "week" => "all",
    "state" => "all",
    "page" => "1"
  }
  @default_form %{
    "prompt" => "",
    "answer" => "",
    "example" => "",
    "explanation" => "",
    "track" => "arbeit"
  }

  @impl true
  def mount(_params, _session, socket) do
    {:ok,
     socket
     |> assign(:page_title, "Karten")
     |> assign(:filters, @default_filters)
     |> assign(:form, @default_form)
     |> assign(:form_errors, %{})
     |> assign(:scenarios, Seed.load_scenarios())
     |> assign_listing()}
  end

  @impl true
  def handle_event("filter", %{"filters" => params}, socket) when is_map(params) do
    filters =
      socket.assigns.filters
      |> Map.merge(
        Map.take(params, ["q", "track", "kind", "scenario", "item_type", "week", "state"])
      )
      |> Map.put("page", "1")

    {:noreply, socket |> assign(:filters, filters) |> assign_listing()}
  end

  def handle_event("filter", _params, socket), do: {:noreply, socket}

  def handle_event("reset_filters", _params, socket) do
    {:noreply, socket |> assign(:filters, @default_filters) |> assign_listing()}
  end

  def handle_event("page", %{"page" => page}, socket) do
    filters = Map.put(socket.assigns.filters, "page", page)
    {:noreply, socket |> assign(:filters, filters) |> assign_listing()}
  end

  def handle_event("save_card", %{"card" => params}, socket) when is_map(params) do
    params = Map.take(params, ["prompt", "answer", "example", "explanation", "track"])

    case Study.create_card(socket.assigns.current_profile.id, params) do
      {:ok, _card} ->
        {:noreply,
         socket
         |> put_flash(:info, "Karte hinzugefügt.")
         |> assign(:filters, @default_filters)
         |> assign(:form, @default_form)
         |> assign(:form_errors, %{})
         |> assign_listing()}

      {:error, changeset} ->
        {:noreply,
         socket
         |> assign(:form, Map.merge(@default_form, params))
         |> assign(:form_errors, form_errors(changeset))}
    end
  end

  def handle_event("save_card", _params, socket), do: {:noreply, socket}

  defp assign_listing(socket) do
    listing = Study.list_cards(socket.assigns.current_profile.id, socket.assigns.filters)
    filters = Map.put(socket.assigns.filters, "page", Integer.to_string(listing.page))
    assign(socket, listing: listing, filters: filters)
  end

  defp form_errors(changeset) do
    Enum.reduce(changeset.errors, %{}, fn {field, {message, opts}}, acc ->
      text = translate_error(field, message, opts)
      Map.update(acc, Atom.to_string(field), [text], &[text | &1])
    end)
  end

  defp translate_error(:prompt, "can't be blank", _opts), do: "Bitte einen Prompt angeben."
  defp translate_error(:answer, "can't be blank", _opts), do: "Bitte eine Antwort angeben."
  defp translate_error(:track, _message, _opts), do: "Bitte eine Kategorie wählen."

  defp translate_error(:prompt, "should be at most %{count} character(s)", opts) do
    "Der Prompt darf höchstens #{opts[:count]} Zeichen lang sein."
  end

  defp translate_error(:answer, "should be at most %{count} character(s)", opts) do
    "Die Antwort darf höchstens #{opts[:count]} Zeichen lang sein."
  end

  defp translate_error(_field, "is invalid", _opts), do: "Bitte eine gültige Eingabe machen."

  defp translate_error(_field, message, opts) do
    Regex.replace(~r/%{(\w+)}/, message, fn _, key ->
      opts |> Keyword.get(String.to_existing_atom(key), key) |> to_string()
    end)
  end

  defp field_error(errors, field) do
    errors |> Map.get(field, []) |> List.first()
  end

  defp state_label(:new), do: "Neu"
  defp state_label(:learning), do: "Lernen"
  defp state_label(:review), do: "Wiederholen"

  defp format_due(due_at), do: Calendar.strftime(due_at, "%d.%m.%Y %H:%M")

  defp scenario_title(scenario, scenarios) do
    slug = Atom.to_string(scenario)

    Enum.find_value(scenarios, slug, fn item ->
      if item["id"] == slug, do: item["title"]
    end)
  end

  defp item_type_label(:phrase), do: "Sätze"
  defp item_type_label(:vocab), do: "Wortschatz"
  defp item_type_label(_), do: nil
end
