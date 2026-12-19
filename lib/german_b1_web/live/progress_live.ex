defmodule GermanB1Web.ProgressLive do
  use GermanB1Web, :live_view

  alias GermanB1.Study

  @impl true
  def mount(_params, _session, socket) do
    dashboard = Study.dashboard(socket.assigns.current_profile.id)
    max_activity = dashboard.activity |> Enum.map(& &1.count) |> Enum.max(fn -> 0 end) |> max(1)

    {:ok,
     socket
     |> assign(:page_title, "Fortschritt")
     |> assign(:dashboard, dashboard)
     |> assign(:max_activity, max_activity)}
  end

  defp bar_height(count, max), do: "#{round(count / max * 100)}%"

  defp format_date(date), do: Calendar.strftime(date, "%d.%m.%Y")
end
