defmodule GermanB1Web.TodayLive do
  use GermanB1Web, :live_view

  alias GermanB1.Study

  @impl true
  def mount(_params, _session, socket) do
    {:ok, socket |> assign(:page_title, "Heute") |> assign_dashboard()}
  end

  @impl true
  def handle_event("save_settings", %{"new_per_day" => value}, socket) do
    case Study.update_settings(%{"new_per_day" => value}) do
      {:ok, _setting} ->
        {:noreply, socket |> put_flash(:info, "Einstellungen gespeichert.") |> assign_dashboard()}

      {:error, changeset} ->
        {:noreply, put_flash(socket, :error, settings_error(changeset))}
    end
  end

  defp assign_dashboard(socket) do
    assign(socket, :dashboard, Study.dashboard())
  end

  defp settings_error(changeset) do
    case changeset.errors do
      [{_field, {message, _opts}} | _] ->
        "Einstellungen konnten nicht gespeichert werden: #{message}"

      _ ->
        "Einstellungen konnten nicht gespeichert werden."
    end
  end

  defp ready?(dashboard), do: dashboard.due_reviews == 0 and dashboard.new_left == 0

  defp format_date(date), do: Calendar.strftime(date, "%d.%m.%Y")
end
