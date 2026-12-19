defmodule GermanB1Web.CardsLive do
  use GermanB1Web, :live_view

  alias GermanB1.{Curriculum, Study}

  @default_filters %{
    "q" => "",
    "track" => "all",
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
     |> assign_listing()}
  end

  @impl true
  def handle_event("filter", %{"filters" => params}, socket) when is_map(params) do
    filters =
      socket.assigns.filters
      |> Map.merge(Map.take(params, ["q", "track", "week", "state"]))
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

    case Study.create_card(params) do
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
    listing = Study.list_cards(socket.assigns.filters)
    filters = Map.put(socket.assigns.filters, "page", Integer.to_string(listing.page))
    assign(socket, listing: listing, filters: filters)
  end

  defp form_errors(changeset) do
    Enum.reduce(changeset.errors, %{}, fn {field, {message, _opts}}, acc ->
      text =
        case {field, message} do
          {:prompt, "can't be blank"} -> "Bitte einen Prompt angeben."
          {:answer, "can't be blank"} -> "Bitte eine Antwort angeben."
          {:track, _} -> "Bitte eine Kategorie wählen."
          {_field, other} -> other
        end

      Map.update(acc, Atom.to_string(field), [text], &[text | &1])
    end)
  end

  defp field_error(errors, field) do
    errors |> Map.get(field, []) |> List.first()
  end

  defp state_label(:new), do: "Neu"
  defp state_label(:learning), do: "Lernen"
  defp state_label(:review), do: "Wiederholen"

  defp format_due(due_at), do: Calendar.strftime(due_at, "%d.%m.%Y %H:%M")
end
