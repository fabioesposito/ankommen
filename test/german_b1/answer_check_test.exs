defmodule GermanB1.AnswerCheckTest do
  use ExUnit.Case, async: true

  alias GermanB1.AnswerCheck

  test "normalize lowercases, strips punctuation and collapses whitespace" do
    assert AnswerCheck.normalize("  Die Frist   läuft am FREITAG ab! ") ==
             "die frist läuft am freitag ab"

    assert AnswerCheck.normalize("E-Mail: test@example.com") == "e mail test example com"
    assert AnswerCheck.normalize("Straße") == "straße"
    assert AnswerCheck.normalize("  ") == ""
  end

  test "dictation_correct? ignores case, punctuation and spacing but not umlauts or ß" do
    assert AnswerCheck.dictation_correct?(
             "  die frist   läuft am freitag ab! ",
             "Die Frist läuft am Freitag ab."
           )

    refute AnswerCheck.dictation_correct?("Die Frist lauft ab.", "Die Frist läuft ab.")
    refute AnswerCheck.dictation_correct?("Strasse", "Straße")
    refute AnswerCheck.dictation_correct?("", "Die Frist läuft ab.")
    assert AnswerCheck.dictation_correct?("Hallo!", "hallo")
  end

  test "diff_tokens reports expected and actual word differences" do
    assert AnswerCheck.diff_tokens("Die Frist läuft ab.", "Die Frist laeuft ab.") == [
             {:eq, ["die", "frist"]},
             {:del, ["läuft"]},
             {:ins, ["laeuft"]},
             {:eq, ["ab"]}
           ]

    assert AnswerCheck.diff_tokens("Hallo Welt", "Hallo Welt") == [{:eq, ["hallo", "welt"]}]
  end

  test "speak_hint matches content words and ignores stopwords" do
    expected = "Könnten Sie das bitte wiederholen?"

    hint = AnswerCheck.speak_hint("könnten sie das wiederholen", expected)
    assert hint.missing == ["bitte"]
    assert hint.all_matched == false
    assert hint.matched == ["könnten", "wiederholen"]

    full = AnswerCheck.speak_hint("Könnten Sie das bitte wiederholen?", expected)
    assert full.all_matched == true
    assert full.missing == []
    assert Enum.sort(full.matched) == Enum.sort(["könnten", "bitte", "wiederholen"])

    stopword_only = AnswerCheck.speak_hint("nur der die das", "der Termin")
    assert stopword_only.missing == ["termin"]
    assert stopword_only.all_matched == false
  end

  test "speak_hint falls back to all expected tokens when only stopwords are expected" do
    wrong = AnswerCheck.speak_hint("etwas anderes", "haben")
    assert wrong.matched == []
    assert wrong.missing == ["haben"]
    assert wrong.all_matched == false

    right = AnswerCheck.speak_hint("haben", "haben")
    assert right.matched == ["haben"]
    assert right.missing == []
    assert right.all_matched == true

    phrase = AnswerCheck.speak_hint("das", "Das ist ...")
    assert phrase.missing == ["ist"]
    assert phrase.all_matched == false
  end
end
