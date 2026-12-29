defmodule Ankommen.StudyTest do
  use Ankommen.DataCase, async: false

  import Ankommen.Fixtures

  alias Ankommen.{Profiles, Seed, Study}
  alias Ankommen.Profiles.Profile

  setup do
    {:ok, profile: profile_fixture()}
  end

  alias Ankommen.Study.{Card, CardState, Review, Setting}

  defp seed_card(id, attrs \\ %{}) do
    Map.merge(
      %{
        "id" => id,
        "week" => 1,
        "track" => "arbeit",
        "kind" => "produce",
        "scenario" => "nachbarn",
        "prompt" => "Prompt #{id}",
        "answer" => "Answer #{id}",
        "example" => "Example #{id}",
        "explanation" => "Explanation #{id}"
      },
      attrs
    )
  end

  describe "settings" do
    test "get_settings/1 creates default row and returns it on later calls", %{profile: profile} do
      Repo.delete_all(Setting)

      settings = Study.get_settings(profile.id, ~D[2026-12-19])

      assert settings.id
      assert settings.new_per_day == 6
      assert settings.start_date == ~D[2026-12-19]

      again = Study.get_settings(profile.id, ~D[2026-12-20])
      assert again.id == settings.id
      assert again.start_date == ~D[2026-12-19]
      assert Repo.aggregate(Setting, :count, :id) == 1
    end

    test "update_settings/1 accepts string integers in range and rejects out of range", %{
      profile: profile
    } do
      Study.get_settings(profile.id, ~D[2026-12-19])

      assert {:ok, %Setting{new_per_day: 7}} =
               Study.update_settings(profile.id, %{"new_per_day" => "7"})

      assert {:error, changeset} = Study.update_settings(profile.id, %{"new_per_day" => "51"})
      assert {"must be less than or equal to %{number}", _} = changeset.errors[:new_per_day]
      assert {:error, _} = Study.update_settings(profile.id, %{"new_per_day" => "-1"})
      assert {:error, _} = Study.update_settings(profile.id, %{"new_per_day" => ""})
      assert {:error, _} = Study.update_settings(profile.id, %{"new_per_day" => "  "})
      assert Repo.get!(Setting, 1).new_per_day == 7

      assert {:ok, %Setting{new_per_day: 0}} =
               Study.update_settings(profile.id, %{"new_per_day" => "0"})
    end
  end

  describe "import_seed/1" do
    test "inserts cards and states for existing profiles and is idempotent without touching state",
         %{profile: profile} do
      cards = [
        seed_card("w01-arbeit-01", %{"prompt" => "Erste Frage", "example" => "Erstes Beispiel"}),
        seed_card("w01-alltag-01", %{"track" => "alltag", "kind" => "recognize", "week" => 1})
      ]

      assert {:ok, %{inserted: 2, updated: 0, total: 2}} = Study.import_seed(cards)
      assert Repo.aggregate(Card, :count, :id) == 2
      assert Repo.aggregate(CardState, :count, :id) == 2
      assert Repo.aggregate(Setting, :count, :id) == 1

      card = Repo.get_by!(Card, external_id: "w01-arbeit-01")
      state = Repo.get_by!(CardState, card_id: card.id, profile_id: profile.id)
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

      updated_state = Repo.get_by!(CardState, card_id: updated_card.id, profile_id: profile.id)
      assert updated_state.state == :review
      assert updated_state.interval_days == 9
    end

    test "leaves custom cards untouched and rolls back all inserts on an invalid card", %{
      profile: profile
    } do
      {:ok, custom} =
        Study.create_card(profile.id, %{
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

    test "persists item_key, scenario and item_type on seed cards" do
      assert {:ok, %{inserted: 1}} =
               Study.import_seed([
                 seed_card("p-nachbarn-01-produce", %{
                   "item_key" => "p-nachbarn-01",
                   "scenario" => "nachbarn",
                   "item_type" => "phrase",
                   "week" => 1
                 })
               ])

      card = Repo.get_by!(Card, external_id: "p-nachbarn-01-produce")
      assert card.item_key == "p-nachbarn-01"
      assert card.scenario == :nachbarn
      assert card.item_type == :phrase
    end
  end

  test "replace_seed/1 imports new cards and deletes stale seed cards with states/reviews, keeping custom cards",
       %{profile: profile} do
    {:ok, _} =
      Study.import_seed([
        seed_card("w01-arbeit-01", %{"scenario" => "nachbarn"}),
        seed_card("w01-arbeit-02", %{"scenario" => "nachbarn"})
      ])

    old = Repo.get_by!(Card, external_id: "w01-arbeit-01")
    old_state = Repo.get_by!(CardState, card_id: old.id, profile_id: profile.id)

    Repo.insert!(%Review{
      card_id: old.id,
      profile_id: profile.id,
      rating: 3,
      prev_state: :new,
      new_state: :learning,
      reviewed_at: ~U[2026-12-19 09:00:00Z],
      interval_after: 0
    })

    Repo.update!(Ecto.Changeset.change(old_state, state: :learning))

    {:ok, custom} =
      Study.create_card(profile.id, %{
        "prompt" => "Eigene Karte",
        "answer" => "own",
        "track" => "alltag"
      })

    custom_state = Repo.get_by!(CardState, card_id: custom.id, profile_id: profile.id)

    Repo.insert!(%Review{
      card_id: custom.id,
      profile_id: profile.id,
      rating: 3,
      prev_state: :new,
      new_state: :learning,
      reviewed_at: ~U[2026-12-19 09:05:00Z],
      interval_after: 0
    })

    Repo.update!(Ecto.Changeset.change(custom_state, state: :learning))

    new_cards = [
      seed_card("p-nachbarn-01-produce", %{
        "scenario" => "nachbarn",
        "item_type" => "phrase",
        "item_key" => "p-nachbarn-01"
      })
    ]

    assert {:ok, %{inserted: 1, updated: 0, total: 1, removed: 2}} =
             Study.replace_seed(new_cards)

    refute Repo.get_by(Card, external_id: "w01-arbeit-01")
    refute Repo.get_by(Card, external_id: "w01-arbeit-02")
    assert Repo.get_by!(Card, external_id: "p-nachbarn-01-produce")
    assert Repo.aggregate(CardState, :count, :id) == 2
    assert Repo.aggregate(Review, :count, :id) == 1

    custom_after = Repo.get!(Card, custom.id)
    assert custom_after.source == :user
    assert Repo.get_by!(CardState, card_id: custom.id, profile_id: profile.id).state == :learning
    assert [%Review{card_id: card_id}] = Repo.all(Review)
    assert card_id == custom.id

    assert {:ok, %{inserted: 0, updated: 1, total: 1, removed: 0}} =
             Study.replace_seed(new_cards)
  end

  describe "create_card/1" do
    test "creates custom cards with week 0, user source, produce kind and increasing positions",
         %{profile: profile} do
      attrs = %{
        "prompt" => "  Guten Morgen  ",
        "answer" => " Good morning ",
        "example" => "   ",
        "explanation" => "",
        "track" => "arbeit"
      }

      assert {:ok, first} = Study.create_card(profile.id, attrs)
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

      assert {:ok, second} =
               Study.create_card(profile.id, Map.put(attrs, "prompt", "Zweite Karte"))

      assert second.position == 1
    end

    test "accepts a valid image_path and rejects invalid ones", %{profile: profile} do
      assert {:ok, card} =
               Study.create_card(profile.id, %{
                 "prompt" => "Bildkarte",
                 "answer" => "with image",
                 "track" => "alltag",
                 "image_path" => "bild_1.png"
               })

      assert card.image_path == "bild_1.png"

      assert {:error, %Ecto.Changeset{}} =
               Study.create_card(profile.id, %{
                 "prompt" => "Böse Karte",
                 "answer" => "bad",
                 "track" => "alltag",
                 "image_path" => "../evil.png"
               })
    end

    test "accepts the wortschatz track and rejects unknown tracks", %{profile: profile} do
      assert {:ok, card} =
               Study.create_card(profile.id, %{
                 "prompt" => "die Frist",
                 "answer" => "the deadline",
                 "track" => "wortschatz"
               })

      assert card.track == :wortschatz

      assert {:error, %Ecto.Changeset{}} =
               Study.create_card(profile.id, %{
                 "prompt" => "Karte",
                 "answer" => "answer",
                 "track" => "unbekannt"
               })
    end

    test "rejects blank prompts and missing tracks without writing anything", %{profile: profile} do
      assert {:error, %Ecto.Changeset{}} =
               Study.create_card(profile.id, %{
                 "prompt" => "   ",
                 "answer" => "x",
                 "track" => "arbeit"
               })

      assert {:error, %Ecto.Changeset{}} =
               Study.create_card(profile.id, %{"prompt" => "Hallo", "answer" => "Hello"})

      assert Repo.aggregate(Card, :count, :id) == 0
      assert Repo.aggregate(CardState, :count, :id) == 0
    end
  end

  describe "list_cards/1" do
    setup %{profile: profile} do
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
        Study.create_card(profile.id, %{
          "prompt" => "Meine Karte",
          "answer" => "my card",
          "example" => "Sonderbeispiel",
          "track" => "alltag"
        })

      %{custom: custom}
    end

    test "orders custom first, then week, position and id", %{profile: profile} do
      listing = Study.list_cards(profile.id, %{})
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

    test "searches prompt, answer, example and explanation", %{profile: profile} do
      assert [%{prompt: "Guten Morgen"}] =
               Study.list_cards(profile.id, %{"q" => "wie geht"}).cards

      assert [%{prompt: "Meine Karte"}] =
               Study.list_cards(profile.id, %{"q" => "Sonderbeispiel"}).cards

      assert [%{prompt: "Der Termin"}] =
               Study.list_cards(profile.id, %{"q" => "appointment"}).cards
    end

    test "filters by track, week and state", %{profile: profile} do
      assert [%{prompt: "Guten Morgen"}] =
               Study.list_cards(profile.id, %{"track" => "arbeit"}).cards

      assert [%{prompt: "Meine Karte"}] = Study.list_cards(profile.id, %{"week" => "0"}).cards
      assert [%{prompt: "die Unterlagen"}] = Study.list_cards(profile.id, %{"week" => "2"}).cards

      work = Repo.get_by!(Card, external_id: "w01-arbeit-01")
      state = Repo.get_by!(CardState, card_id: work.id, profile_id: profile.id)

      Repo.update!(
        Ecto.Changeset.change(state, state: :learning, due_at: ~U[2026-12-19 10:10:00Z])
      )

      assert [%{prompt: "Guten Morgen"}] =
               Study.list_cards(profile.id, %{"state" => "learning"}).cards

      assert length(Study.list_cards(profile.id, %{"state" => "new"}).cards) == 3
    end

    test "filters by kind and keeps scenario/item_type on cards", %{profile: profile} do
      cards = [
        seed_card("p-nachbarn-01-produce", %{
          "track" => "wortschatz",
          "item_key" => "p-nachbarn-01",
          "scenario" => "nachbarn",
          "item_type" => "phrase",
          "prompt" => "Phrase prompt"
        }),
        seed_card("p-nachbarn-01-listen", %{
          "track" => "wortschatz",
          "item_key" => "p-nachbarn-01",
          "scenario" => "nachbarn",
          "item_type" => "phrase",
          "kind" => "listen",
          "prompt" => "Höre und schreibe den Satz."
        })
      ]

      {:ok, _} = Study.import_seed(cards)

      assert Enum.map(Study.list_cards(profile.id, %{"kind" => "listen"}).cards, & &1.external_id) ==
               [
                 "p-nachbarn-01-listen"
               ]

      assert length(Study.list_cards(profile.id, %{"kind" => "all"}).cards) == 6
      card = Study.list_cards(profile.id, %{"q" => "Phrase prompt"}).cards |> hd()
      assert card.scenario == :nachbarn
      assert card.item_type == :phrase
    end

    test "filters by scenario and item_type", %{profile: profile} do
      {:ok, _} =
        Study.import_seed([
          seed_card("p-nachbarn-01-produce", %{
            "scenario" => "nachbarn",
            "item_type" => "phrase",
            "item_key" => "p-nachbarn-01"
          }),
          seed_card("w-alltag-01-produce", %{
            "scenario" => "alltag",
            "item_type" => "vocab",
            "item_key" => "w-alltag-01"
          })
        ])

      assert [%{external_id: "p-nachbarn-01-produce"}] =
               Study.list_cards(profile.id, %{
                 "scenario" => "nachbarn",
                 "q" => "Prompt p-nachbarn"
               }).cards

      assert [%{external_id: "w-alltag-01-produce"}] =
               Study.list_cards(profile.id, %{"item_type" => "vocab", "q" => "Prompt w-alltag"}).cards

      assert Study.list_cards(profile.id, %{"scenario" => "arbeit", "q" => "Prompt w-alltag"}).cards ==
               []
    end

    test "paginates 50 per page and clamps page numbers", %{profile: profile} do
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

      page1 = Study.list_cards(profile.id, %{"page" => "1"})
      assert page1.total == 120
      assert page1.total_pages == 3
      assert length(page1.cards) == 50

      page3 = Study.list_cards(profile.id, %{"page" => "3"})
      assert length(page3.cards) == 20

      clamped = Study.list_cards(profile.id, %{"page" => "99"})
      assert clamped.page == 3
      assert length(clamped.cards) == 20
    end
  end

  describe "scenario_progress/0" do
    test "computes phrase and word progress with active skill maturity and dormant speak handling",
         %{profile: profile} do
      previous = System.get_env("DEEPSEEK_API_KEY")

      on_exit(fn ->
        if previous,
          do: System.put_env("DEEPSEEK_API_KEY", previous),
          else: System.delete_env("DEEPSEEK_API_KEY")
      end)

      System.put_env("DEEPSEEK_API_KEY", "sk-test")
      Study.get_settings(profile.id, ~D[2026-12-19])

      cards =
        Seed.expand_phrase_item(
          %{
            "id" => "p-nachbarn-01",
            "prompt" => "Ask about the weekend.",
            "english" => "How was the weekend?",
            "answer" => "Wie war das Wochenende?",
            "explanation" => "Frage"
          },
          "nachbarn",
          1
        ) ++
          Seed.expand_word_item(
            %{
              "id" => "w-nachbarn-01",
              "type" => "noun",
              "term" => "die Nachbarschaft",
              "prompt" => "the neighborhood",
              "example" => "Die Nachbarschaft ist freundlich.",
              "explanation" => "die Nachbarschaft, -en"
            },
            "nachbarn",
            1
          )

      {:ok, _} = Study.import_seed(cards)

      for id <- ["p-nachbarn-01-produce", "p-nachbarn-01-understand", "p-nachbarn-01-listen"] do
        card = Repo.get_by!(Card, external_id: id)
        state = Repo.get_by!(CardState, card_id: card.id, profile_id: profile.id)
        Repo.update!(Ecto.Changeset.change(state, state: :review, interval_days: 25))
      end

      speak_card = Repo.get_by!(Card, external_id: "p-nachbarn-01-speak")
      speak_state = Repo.get_by!(CardState, card_id: speak_card.id, profile_id: profile.id)
      Repo.update!(Ecto.Changeset.change(speak_state, state: :learning, interval_days: 0))

      word_card = Repo.get_by!(Card, external_id: "w-nachbarn-01-produce")
      word_state = Repo.get_by!(CardState, card_id: word_card.id, profile_id: profile.id)
      Repo.update!(Ecto.Changeset.change(word_state, state: :learning, interval_days: 0))

      progress = Study.scenario_progress(profile.id)
      assert Enum.sort(Map.keys(progress)) == [:alltag, :arbeit, :behoerde, :nachbarn]

      nachbarn = progress[:nachbarn]
      assert nachbarn.phrase_total == 1
      assert nachbarn.phrase_seen == 1
      assert nachbarn.phrase_mature == 0
      assert nachbarn.word_total == 1
      assert nachbarn.word_seen == 1
      assert nachbarn.word_mature == 0

      assert Enum.map(nachbarn.skills, &{&1.kind, &1.seen, &1.mature, &1.total}) == [
               {:produce, 1, 1, 1},
               {:speak, 1, 0, 1},
               {:understand, 1, 1, 1},
               {:listen, 1, 1, 1}
             ]

      System.delete_env("DEEPSEEK_API_KEY")
      dormant = Study.scenario_progress(profile.id)[:nachbarn]

      assert Enum.find(dormant.skills, &(&1.kind == :speak)).total == 0
      assert dormant.phrase_mature == 1

      assert Study.scenario_progress(profile.id)[:arbeit].phrase_total == 0
    end
  end

  describe "profile isolation" do
    test "profiles have isolated settings, queue, reviews, custom cards and lists", %{
      profile: profile_b
    } do
      {:ok, profile_a} = Profiles.create_profile(%{"name" => "Profil A"})

      cards = [
        seed_card("w01-arbeit-01", %{
          "prompt" => "Eins",
          "scenario" => "nachbarn",
          "item_type" => "phrase",
          "item_key" => "x-phrase-01"
        }),
        seed_card("w01-arbeit-02", %{"prompt" => "Zwei"})
      ]

      {:ok, _} = Study.import_seed(cards)

      now = ~U[2026-12-19 10:00:00Z]
      {:ok, _} = Study.update_settings(profile_a.id, %{"new_per_day" => "0"})
      {:ok, _} = Study.update_settings(profile_b.id, %{"new_per_day" => "5"})

      assert Study.get_settings(profile_a.id).new_per_day == 0
      assert Study.get_settings(profile_b.id).new_per_day == 5

      {:ok, custom_a} =
        Study.create_card(profile_a.id, %{
          "prompt" => "Nur A",
          "answer" => "only a",
          "track" => "alltag"
        })

      assert Enum.any?(Study.list_cards(profile_a.id, %{}).cards, &(&1.id == custom_a.id))
      refute Enum.any?(Study.list_cards(profile_b.id, %{}).cards, &(&1.id == custom_a.id))

      {:ok, custom_b} =
        Study.create_card(profile_b.id, %{
          "prompt" => "Nur B",
          "answer" => "only b",
          "track" => "alltag"
        })

      refute custom_b.id == custom_a.id

      card = Repo.get_by!(Card, external_id: "w01-arbeit-01")
      assert {:ok, _} = Study.review_card(profile_a.id, card.id, :good, now)

      assert Repo.get_by!(CardState, card_id: card.id, profile_id: profile_a.id).state != :new
      assert Repo.get_by!(CardState, card_id: card.id, profile_id: profile_b.id).state == :new

      dashboard_a = Study.dashboard(profile_a.id, now)
      dashboard_b = Study.dashboard(profile_b.id, now)
      assert dashboard_a.total_reviews == 1
      assert dashboard_b.total_reviews == 0

      assert Study.build_queue(profile_a.id, now) == []

      assert Enum.map(Study.build_queue(profile_b.id, now), & &1.prompt) |> Enum.sort() == [
               "Eins",
               "Nur B",
               "Zwei"
             ]

      assert Study.scenario_progress(profile_a.id)[:nachbarn].phrase_seen > 0
      assert Study.scenario_progress(profile_b.id)[:nachbarn].phrase_seen == 0
    end

    test "import_seed creates states for every existing profile and replace_seed removes stale cards for all profiles",
         %{profile: profile_a} do
      {:ok, profile_b} = Profiles.create_profile(%{"name" => "Profil B"})

      {:ok, _} = Study.import_seed([seed_card("x-1", %{"item_type" => "phrase"})])
      card = Repo.get_by!(Card, external_id: "x-1")

      for profile <- [profile_a, profile_b] do
        assert Repo.get_by!(CardState, card_id: card.id, profile_id: profile.id).state == :new
      end

      Repo.insert!(%Review{
        card_id: card.id,
        profile_id: profile_a.id,
        rating: 3,
        prev_state: :new,
        new_state: :learning,
        reviewed_at: ~U[2026-12-19 09:00:00Z],
        interval_after: 0
      })

      assert {:ok, %{removed: 1}} = Study.replace_seed([])

      refute Repo.get_by(Card, external_id: "x-1")
      assert Repo.aggregate(from(s in CardState, where: s.card_id == ^card.id), :count, :id) == 0
      assert Repo.aggregate(from(r in Review, where: r.card_id == ^card.id), :count, :id) == 0
    end

    test "import_seed no longer creates settings" do
      Repo.delete_all(Profile)

      assert {:ok, %{inserted: 1}} = Study.import_seed([seed_card("y-1")])

      assert Repo.aggregate(Card, :count, :id) == 1
      assert Repo.aggregate(Profiles.Profile, :count, :id) == 0
      assert Repo.aggregate(Setting, :count, :id) == 0
      assert Repo.aggregate(CardState, :count, :id) == 0
    end
  end
end
