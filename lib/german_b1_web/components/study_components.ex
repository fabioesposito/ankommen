defmodule GermanB1Web.StudyComponents do
  @moduledoc "Reusable study badges, progress bars and weekday labels."

  use Phoenix.Component

  alias GermanB1.Curriculum

  attr :track, :atom, required: true

  def track_badge(assigns) do
    ~H"""
    <span class={"badge badge-track badge-track-#{@track}"}>
      {Curriculum.track_label(@track)}
    </span>
    """
  end

  attr :kind, :atom, required: true

  def kind_badge(assigns) do
    assigns = assign(assigns, :label, kind_label(assigns.kind))

    ~H"""
    <span class={"badge badge-kind badge-kind-#{@kind}"}>{@label}</span>
    """
  end

  attr :value, :integer, required: true
  attr :total, :integer, required: true
  attr :label, :string, default: nil

  def progress_bar(assigns) do
    percent =
      if assigns.total > 0 do
        (assigns.value / assigns.total * 100) |> round() |> min(100) |> max(0)
      else
        0
      end

    assigns = assign(assigns, :percent, percent)

    ~H"""
    <div
      class="progress"
      role="progressbar"
      aria-valuenow={@value}
      aria-valuemin="0"
      aria-valuemax={@total}
      aria-label={@label}
    >
      <div class="progress-fill" style={"width: #{@percent}%"}></div>
    </div>
    """
  end

  attr :date, :any, required: true

  def weekday_short(assigns) do
    assigns = assign(assigns, :label, Curriculum.weekday_label(Date.day_of_week(assigns.date)))

    ~H"""
    {@label}
    """
  end

  defp kind_label(:recognize), do: "Erkennen"
  defp kind_label(:produce), do: "Produzieren"
  defp kind_label(:cloze), do: "Lücke"
  defp kind_label(:listen), do: "Hören"
  defp kind_label(:speak), do: "Sprechen"
  defp kind_label(:understand), do: "Verstehen"
end
