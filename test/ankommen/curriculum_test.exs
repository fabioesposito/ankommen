defmodule Ankommen.CurriculumTest do
  use ExUnit.Case, async: true

  alias Ankommen.Curriculum

  test "has all twelve module titles" do
    titles = Curriculum.week_titles()

    assert map_size(titles) == 12
    assert titles[1] == "Ankommen & Grundlagen"
    assert titles[2] == "Termine & Vergangenheit"
    assert titles[12] == "Prüfungs- & Alltagssimulation"
    assert Curriculum.week_title(1) == "Ankommen & Grundlagen"
  end

  test "tracks, labels and weekdays are complete" do
    assert Curriculum.tracks() == [:wortschatz, :arbeit, :alltag, :behoerde, :sprache]
    assert Curriculum.track_label(:wortschatz) == "Wortschatz"
    assert Curriculum.track_label(:behoerde) == "Behörde"
    assert Curriculum.weekday_label(1) == "Mo"
    assert Curriculum.weekday_label(7) == "So"
  end
end
