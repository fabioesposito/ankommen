defmodule GermanB1.StudyTest do
  use GermanB1.DataCase, async: false

  alias GermanB1.Study
  alias GermanB1.Study.{Card, CardState, Review, Setting}

  defp seed_card(id, attrs \\ %{}) do
    Map.merge(
      %{
        "id" => id,
        "week" => 1,
        "track" => "arbeit",
        "kind" => "produce",
        "prompt" => "Prompt #{id}",
        "answer" => "Answer #{id}",
        "example" => "Example #{id}",
        "explanation" => "Explanation #{id}"
      },
      attrs
    )
  end

  describe "settings" do
    test "get_settings/1 creates default row and returns it on later calls" do
      settings = Study.get_settings(~D[2026-12-19])

      assert settings.id == 1
      assert settings.new_per_day == 10
      assert settings.start_date == ~D[2026-12-19]

      again = Study.get_settings(~D[2026-12-20])
      assert again.id == settings.id
      assert again.start_date == ~D[2026-12-19]
      assert Repo.aggregate(Setting, :count, :id) == 1
    end

    test "update_settings/1 accepts string integers in range and rejects out of range" do
      Study.get_settings(~D[2026-12-19])

      assert {:ok, %Setting{new_per_day: 7}} = Study.update_settings(%{"new_per_day" => "7"})
      assert {:error, changeset} = Study.update_settings(%{"new_per_day" => "51"})
      assert {"must be less than or equal to %{number}", _} = changeset.errors[:new_per_day]
      assert {:error, _} = Study.update_settings(%{"new_per_day" => "-1"})
      assert {:error, _} = Study.update_settings(%{"new_per_day" => ""})
      assert {:error, _} = Study.update_settings(%{"new_per_day" => "  "})
      assert Repo.get!(Setting, 1).new_per_day == 7
      assert {:ok, %Setting{new_per_day: 0}} = Study.update_settings(%{"new_per_day" => "0"})
    end
  end

  describe "import_seed/1" do
    test "inserts cards and states, creates settings, and is idempotent without touching state" do
      cards = [
        seed_card("w01-arbeit-01", %{"prompt" => "Erste Frage", "example" => "Erstes Beispiel"}),
        seed_card("w01-alltag-01", %{"track" => "alltag", "kind" => "recognize", "week" => 1})
      ]

      assert {:ok, %{inserted: 2, updated: 0, total: 2}} = Study.import_seed(cards)
      assert Repo.aggregate(Card, :count, :id) == 2
      assert Repo.aggregate(CardState, :count, :id) == 2
      assert Repo.aggregate(Setting, :count, :id) == 1

      card = Repo.get_by!(Card, external_id: "w01-arbeit-01")
      state = Repo.get_by!(CardState, card_id: card.id)
      Repo.update!(Ecto.Changeset.change(state, state: :review, interval_days: 9))

      edited = [
        seed_card("w01-arbeit-01", %{
          "prompt" => "Geänderte Frage",
          "example" => "Geändertes Beispiel"
        }),
        hd(tl(cards))
      ]

      assert {:ok, %{inserted: 0, updated: 2, total: 2}} = Study.import_seed(edited)

      updated_card = Repo.get_by!(Card, external_id: "w01-arbeit-01")
      assert updated_card.prompt == "Geänderte Frage"
      assert updated_card.example == "Geändertes Beispiel"

      updated_state = Repo.get_by!(CardState, card_id: updated_card.id)
      assert updated_state.state == :review
      assert updated_state.interval_days == 9
    end

    test "leaves custom cards untouched and rolls back all inserts on an invalid card" do
      {:ok, custom} =
        Study.create_card(%{
          "prompt" => "Eigene Karte",
          "answer" => "My card",
          "track" => "alltag"
        })

      assert {:ok, %{inserted: 1}} = Study.import_seed([seed_card("w01-arbeit-01")])

      invalid = [
        seed_card("w01-arbeit-02"),
        seed_card("w01-arbeit-03", %{"prompt" => "   "})
      ]

      assert {:error, %Ecto.Changeset{}} = Study.import_seed(invalid)
      assert Repo.aggregate(Card, :count, :id) == 2
      refute Repo.get_by(Card, external_id: "w01-arbeit-02")

      custom_after = Repo.get!(Card, custom.id)
      assert custom_after.prompt == "Eigene Karte"
      assert custom_after.source == :user
    end

    test "persists item_key and grammar_topic on seed cards" do
      assert {:ok, %{inserted: 1}} =
               Study.import_seed([
                 seed_card("v0001-produce", %{"item_key" => "v0001", "grammar_topic" => "perfekt"})
               ])

      card = Repo.get_by!(Card, external_id: "v0001-produce")
      assert card.item_key == "v0001"
      assert card.grammar_topic == "perfekt"
    end
  end

  describe "create_card/1" do
    test "creates custom cards with week 0, user source, produce kind and increasing positions" do
      attrs = %{
        "prompt" => "  Guten Morgen  ",
        "answer" => " Good morning ",
        "example" => "   ",
        "explanation" => "",
        "track" => "arbeit"
      }

      assert {:ok, first} = Study.create_card(attrs)
      assert first.prompt == "Guten Morgen"
      assert first.answer == "Good morning"
      assert first.example == nil
      assert first.explanation == nil
      assert first.week == 0
      assert first.source == :user
      assert first.kind == :produce
      assert first.position == 0
      assert first.state.state == :new
      assert first.state.card_id == first.id

      assert {:ok, second} = Study.create_card(Map.put(attrs, "prompt", "Zweite Karte"))
      assert second.position == 1
    end

    test "accepts the wortschatz track and rejects unknown tracks" do
      assert {:ok, card} =
               Study.create_card(%{
                 "prompt" => "die Frist",
                 "answer" => "the deadline",
                 "track" => "wortschatz"
               })

      assert card.track == :wortschatz

      assert {:error, %Ecto.Changeset{}} =
               Study.create_card(%{
                 "prompt" => "Karte",
                 "answer" => "answer",
                 "track" => "unbekannt"
               })
    end

    test "rejects blank prompts and missing tracks without writing anything" do
      assert {:error, %Ecto.Changeset{}} =
               Study.create_card(%{"prompt" => "   ", "answer" => "x", "track" => "arbeit"})

      assert {:error, %Ecto.Changeset{}} =
               Study.create_card(%{"prompt" => "Hallo", "answer" => "Hello"})

      assert Repo.aggregate(Card, :count, :id) == 0
      assert Repo.aggregate(CardState, :count, :id) == 0
    end
  end

  describe "list_cards/1" do
    setup do
      cards = [
        seed_card("w01-arbeit-01", %{
          "prompt" => "Guten Morgen",
          "answer" => "Good morning",
          "example" => "Guten Morgen, wie geht es Ihnen?",
          "week" => 1,
          "track" => "arbeit"
        }),
        seed_card("w01-alltag-01", %{
          "prompt" => "Der Termin",
          "answer" => "the appointment",
          "example" => "Ich habe einen Termin beim Arzt.",
          "week" => 1,
          "track" => "alltag",
          "kind" => "recognize"
        }),
        seed_card("w02-behoerde-01", %{
          "prompt" => "die Unterlagen",
          "answer" => "the documents",
          "example" => "Bringen Sie bitte alle Unterlagen mit.",
          "week" => 2,
          "track" => "behoerde",
          "kind" => "cloze"
        })
      ]

      {:ok, _} = Study.import_seed(cards)

      {:ok, custom} =
        Study.create_card(%{
          "prompt" => "Meine Karte",
          "answer" => "my card",
          "example" => "Sonderbeispiel",
          "track" => "alltag"
        })

      %{custom: custom}
    end

    test "orders custom first, then week, position and id" do
      listing = Study.list_cards(%{})
      assert listing.total == 4

      assert Enum.map(listing.cards, & &1.prompt) == [
               "Meine Karte",
               "Guten Morgen",
               "Der Termin",
               "die Unterlagen"
             ]

      assert Enum.all?(listing.cards, &(&1.state.state == :new))
      assert listing.page == 1
      assert listing.total_pages == 1
    end

    test "searches prompt, answer, example and explanation" do
      assert [%{prompt: "Guten Morgen"}] = Study.list_cards(%{"q" => "wie geht"}).cards
      assert [%{prompt: "Meine Karte"}] = Study.list_cards(%{"q" => "Sonderbeispiel"}).cards
      assert [%{prompt: "Der Termin"}] = Study.list_cards(%{"q" => "appointment"}).cards
    end

    test "filters by track, week and state" do
      assert [%{prompt: "Guten Morgen"}] = Study.list_cards(%{"track" => "arbeit"}).cards
      assert [%{prompt: "Meine Karte"}] = Study.list_cards(%{"week" => "0"}).cards
      assert [%{prompt: "die Unterlagen"}] = Study.list_cards(%{"week" => "2"}).cards

      work = Repo.get_by!(Card, external_id: "w01-arbeit-01")
      state = Repo.get_by!(CardState, card_id: work.id)

      Repo.update!(
        Ecto.Changeset.change(state, state: :learning, due_at: ~U[2026-12-19 10:10:00Z])
      )

      assert [%{prompt: "Guten Morgen"}] = Study.list_cards(%{"state" => "learning"}).cards
      assert length(Study.list_cards(%{"state" => "new"}).cards) == 3
    end

    test "filters by kind and grammar topic and reports grammar progress" do
      cards = [
        seed_card("v0001-produce", %{"track" => "wortschatz", "item_key" => "v0001"}),
        seed_card("v0001-listen", %{
          "track" => "wortschatz",
          "item_key" => "v0001",
          "kind" => "listen",
          "prompt" => "Höre und schreibe den Satz."
        }),
        seed_card("g-perfekt-01", %{
          "track" => "sprache",
          "prompt" => "Perfekt 1",
          "grammar_topic" => "perfekt"
        }),
        seed_card("g-perfekt-02", %{
          "track" => "sprache",
          "prompt" => "Perfekt 2",
          "grammar_topic" => "perfekt"
        })
      ]

      {:ok, _} = Study.import_seed(cards)

      assert Enum.map(Study.list_cards(%{"kind" => "listen"}).cards, & &1.external_id) == [
               "v0001-listen"
             ]

      assert length(Study.list_cards(%{"grammar_topic" => "perfekt"}).cards) == 2
      assert length(Study.list_cards(%{"kind" => "all", "grammar_topic" => "all"}).cards) == 8

      [first | _] = Study.list_cards(%{"grammar_topic" => "perfekt"}).cards
      {:ok, _} = Study.review_card(first.id, :good, ~U[2026-12-19 10:00:00Z])

      assert Study.grammar_progress() == %{"perfekt" => %{seen: 1, total: 2}}
    end

    test "paginates 50 per page and clamps page numbers" do
      Repo.delete_all(Review)
      Repo.delete_all(CardState)
      Repo.delete_all(Card)

      cards =
        for i <- 1..120 do
          seed_card("w01-arbeit-#{String.pad_leading(Integer.to_string(i), 3, "0")}", %{
            "prompt" => "Karte #{i}",
            "answer" => "Answer #{i}",
            "example" => "Example #{i}"
          })
        end

      {:ok, _} = Study.import_seed(cards)

      page1 = Study.list_cards(%{"page" => "1"})
      assert page1.total == 120
      assert page1.total_pages == 3
      assert length(page1.cards) == 50

      page3 = Study.list_cards(%{"page" => "3"})
      assert length(page3.cards) == 20

      clamped = Study.list_cards(%{"page" => "99"})
      assert clamped.page == 3
      assert length(clamped.cards) == 20
    end
  end
end
