defmodule GermanB1Web.TodayLive do
  use GermanB1Web, :live_view

  alias GermanB1.Study

  @impl true
  def mount(_params, _session, socket) do
    {:ok, socket |> assign(:page_title, "Heute") |> assign_dashboard()}
  end

  @impl true
  def handle_event("save_settings", %{"new_per_day" => value}, socket) do
    case Study.update_settings(socket.assigns.current_profile.id, %{"new_per_day" => value}) do
      {:ok, _setting} ->
        {:noreply, socket |> put_flash(:info, "Einstellungen gespeichert.") |> assign_dashboard()}

      {:error, changeset} ->
        {:noreply, put_flash(socket, :error, settings_error(changeset))}
    end
  end

  defp assign_dashboard(socket) do
    assign(socket, :dashboard, Study.dashboard(socket.assigns.current_profile.id))
  end

  defp settings_error(%Ecto.Changeset{errors: [_ | _]}) do
    "Einstellungen konnten nicht gespeichert werden: Bitte eine Zahl von 0 bis 50 eingeben."
  end

  defp settings_error(_changeset) do
    "Einstellungen konnten nicht gespeichert werden."
  end

  defp ready?(dashboard), do: dashboard.due_reviews == 0 and dashboard.new_left == 0

  defp format_date(date), do: Calendar.strftime(date, "%d.%m.%Y")
end
