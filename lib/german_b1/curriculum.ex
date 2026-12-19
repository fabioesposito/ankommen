defmodule GermanB1.Curriculum do
  @moduledoc "Fixed 12-week curriculum metadata for the B1 seed deck."

  @tracks [:wortschatz, :arbeit, :alltag, :behoerde, :sprache]
  @track_labels %{
    wortschatz: "Wortschatz",
    arbeit: "Arbeit",
    alltag: "Alltag",
    behoerde: "Behörde",
    sprache: "Sprache"
  }
  @week_titles %{
    1 => "Ankommen & Grundlagen",
    2 => "Termine & Vergangenheit",
    3 => "Wohnen & Fälle",
    4 => "Meinung & Nebensätze",
    5 => "Höflichkeit & Gewohnheiten",
    6 => "Vergleichen & Bedingungen",
    7 => "Probleme & Erklärungen",
    8 => "Wünsche & Vorschläge",
    9 => "Prozesse & Gesundheit",
    10 => "Diskutieren & Telefonieren",
    11 => "Zusammenfassen & Ziele",
    12 => "Prüfungs- & Alltagssimulation"
  }
  @weekdays %{1 => "Mo", 2 => "Di", 3 => "Mi", 4 => "Do", 5 => "Fr", 6 => "Sa", 7 => "So"}

  def tracks, do: @tracks
  def track_labels, do: @track_labels
  def track_label(track), do: Map.fetch!(@track_labels, track)
  def week_titles, do: @week_titles
  def week_title(week), do: Map.fetch!(@week_titles, week)
  def weekdays, do: @weekdays
  def weekday_label(day_of_week), do: Map.fetch!(@weekdays, day_of_week)
end
