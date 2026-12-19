defmodule GermanB1.CurriculumTest do
  use ExUnit.Case, async: true

  alias GermanB1.Curriculum

  test "weekly counts sum to 25 and track totals are twelve weeks" do
    week_counts = Curriculum.week_counts()

    assert Enum.sum(Map.values(week_counts)) == 25
    assert Curriculum.week_total() == 25

    for {track, count} <- week_counts do
      assert Curriculum.track_totals()[track] == count * 12
    end

    assert Enum.sum(Map.values(Curriculum.track_totals())) == Curriculum.seed_total()
    assert Curriculum.seed_total() == 300
  end

  test "has all twelve week titles" do
    titles = Curriculum.week_titles()

    assert map_size(titles) == 12
    assert titles[1] == "Ankommen & Grundlagen"
    assert titles[2] == "Termine & Vergangenheit"
    assert titles[12] == "Prüfungs- & Alltagssimulation"
    assert Curriculum.week_title(1) == "Ankommen & Grundlagen"
  end

  test "tracks, labels and weekdays are complete" do
    assert Curriculum.tracks() == [:arbeit, :alltag, :behoerde, :sprache]
    assert Curriculum.track_label(:behoerde) == "Behörde"
    assert Curriculum.weekday_label(1) == "Mo"
    assert Curriculum.weekday_label(7) == "So"
  end
end
