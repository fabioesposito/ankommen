defmodule GermanB1.GrammarTest do
  use ExUnit.Case, async: true

  alias GermanB1.Grammar

  test "loads 35 valid grammar topics sorted by module" do
    topics = Grammar.topics()

    assert length(topics) == 35
    ids = Enum.map(topics, & &1["id"])
    assert length(Enum.uniq(ids)) == 35
    assert topics == Enum.sort_by(topics, &{&1["module"], &1["id"]})

    for topic <- topics do
      assert is_binary(topic["id"]) and topic["id"] != ""
      assert topic["module"] in 1..12
      assert is_binary(topic["title"]) and String.trim(topic["title"]) != ""
      assert is_binary(topic["summary"]) and String.trim(topic["summary"]) != ""
      assert is_list(topic["sections"]) and topic["sections"] != []

      for section <- topic["sections"] do
        assert is_binary(section["heading"]) and String.trim(section["heading"]) != ""
        assert is_binary(section["text"]) and String.trim(section["text"]) != ""
        assert is_list(section["examples"]) and section["examples"] != []

        for example <- section["examples"] do
          assert is_binary(example["de"]) and String.trim(example["de"]) != ""
          assert is_binary(example["en"]) and String.trim(example["en"]) != ""
        end
      end
    end
  end

  test "get/1 finds a topic by id and returns nil when missing" do
    [first | _] = Grammar.topics()

    assert %{"id" => id, "title" => _} = Grammar.get(first["id"])
    assert id == first["id"]
    assert Grammar.get("does-not-exist") == nil
  end
end
