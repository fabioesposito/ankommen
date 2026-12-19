defmodule GermanB1.SchedulerTest do
  use ExUnit.Case, async: true

  alias GermanB1.Scheduler

  @now ~U[2026-12-19 10:00:00Z]

  defp minutes(n), do: DateTime.add(@now, n * 60, :second)
  defp days(n), do: DateTime.add(@now, n * 86_400, :second)

  defp learning(step, interval \\ 0),
    do: %{Scheduler.new_state() | state: :learning, step: step, interval_days: interval}

  defp review(interval, ease),
    do: %{
      Scheduler.new_state()
      | state: :review,
        interval_days: interval,
        ease: ease,
        repetitions: 2
    }

  describe "new cards" do
    test "again, hard and good enter learning with the right step and delay" do
      again = Scheduler.apply(Scheduler.new_state(), :again, @now)
      assert %{state: :learning, step: 0, due_at: due} = again
      assert due == minutes(1)
      assert again.interval_days == 0

      hard = Scheduler.apply(Scheduler.new_state(), :hard, @now)
      assert %{state: :learning, step: 0, due_at: due} = hard
      assert due == minutes(6)

      good = Scheduler.apply(Scheduler.new_state(), :good, @now)
      assert %{state: :learning, step: 1, due_at: due} = good
      assert due == minutes(10)
    end

    test "easy graduates immediately with a four day interval" do
      easy = Scheduler.apply(Scheduler.new_state(), :easy, @now)

      assert %{state: :review, interval_days: 4, repetitions: 1, due_at: due} = easy
      assert due == days(4)
      assert easy.ease == 2.5
    end
  end

  describe "learning cards" do
    test "step 0 transitions" do
      again = Scheduler.apply(learning(0), :again, @now)
      assert %{state: :learning, step: 0, due_at: due} = again
      assert due == minutes(1)

      hard = Scheduler.apply(learning(0), :hard, @now)
      assert %{state: :learning, step: 0, due_at: due} = hard
      assert due == minutes(6)

      good = Scheduler.apply(learning(0), :good, @now)
      assert %{state: :learning, step: 1, due_at: due} = good
      assert due == minutes(10)

      easy = Scheduler.apply(learning(0), :easy, @now)
      assert %{state: :review, interval_days: 4, repetitions: 1} = easy
    end

    test "step 1 transitions for a new card" do
      again = Scheduler.apply(learning(1), :again, @now)
      assert %{state: :learning, step: 0, due_at: due} = again
      assert due == minutes(1)

      hard = Scheduler.apply(learning(1), :hard, @now)
      assert %{state: :learning, step: 1, due_at: due} = hard
      assert due == minutes(10)

      good = Scheduler.apply(learning(1), :good, @now)
      assert %{state: :review, interval_days: 1, repetitions: 1, due_at: due} = good
      assert due == days(1)

      easy = Scheduler.apply(learning(1), :easy, @now)
      assert %{state: :review, interval_days: 4} = easy
    end

    test "lapsed cards keep their reduced interval on graduation" do
      good = Scheduler.apply(learning(1, 5), :good, @now)
      assert %{state: :review, interval_days: 5, due_at: due} = good
      assert due == days(5)

      easy = Scheduler.apply(learning(1, 5), :easy, @now)
      assert %{state: :review, interval_days: 5} = easy

      easy_floor = Scheduler.apply(learning(1, 2), :easy, @now)
      assert %{state: :review, interval_days: 4} = easy_floor
    end
  end

  describe "review cards" do
    test "again lapses to learning with reduced interval and lower ease" do
      result = Scheduler.apply(review(12, 2.5), :again, @now)

      assert %{state: :learning, step: 0, interval_days: 2, lapses: 1, repetitions: 2} = result
      assert result.due_at == minutes(1)
      assert_in_delta result.ease, 2.3, 0.0001
    end

    test "hard increases interval modestly and lowers ease" do
      result = Scheduler.apply(review(12, 2.5), :hard, @now)

      assert %{state: :review, interval_days: 14, repetitions: 3} = result
      assert result.due_at == days(14)
      assert_in_delta result.ease, 2.35, 0.0001
    end

    test "good multiplies interval by ease" do
      result = Scheduler.apply(review(12, 2.5), :good, @now)

      assert %{state: :review, interval_days: 30, repetitions: 3} = result
      assert result.due_at == days(30)
      assert result.ease == 2.5
    end

    test "easy multiplies by ease and 1.3, then raises ease" do
      result = Scheduler.apply(review(12, 2.5), :easy, @now)

      assert %{state: :review, interval_days: 39, repetitions: 3} = result
      assert result.due_at == days(39)
      assert_in_delta result.ease, 2.65, 0.0001
    end

    test "ease never drops below 1.3" do
      hard = Scheduler.apply(review(12, 1.4), :hard, @now)
      assert hard.ease == 1.3

      again = Scheduler.apply(review(12, 1.4), :again, @now)
      assert again.ease == 1.3
    end
  end

  describe "preview/2" do
    test "new card labels" do
      assert Scheduler.preview(Scheduler.new_state(), @now) == %{
               again: "1 Min",
               hard: "6 Min",
               good: "10 Min",
               easy: "4 Tage"
             }
    end

    test "learning step 1 new card labels" do
      assert Scheduler.preview(learning(1), @now) == %{
               again: "1 Min",
               hard: "10 Min",
               good: "1 Tag",
               easy: "4 Tage"
             }
    end

    test "review card labels" do
      assert Scheduler.preview(review(12, 2.5), @now) == %{
               again: "1 Min",
               hard: "14 Tage",
               good: "30 Tage",
               easy: "39 Tage"
             }
    end
  end

  describe "rating helpers" do
    test "convert between atoms, integers and strings" do
      assert Scheduler.rating_value(:again) == 1
      assert Scheduler.rating_value(:hard) == 2
      assert Scheduler.rating_value(:good) == 3
      assert Scheduler.rating_value(:easy) == 4

      assert Scheduler.rating_from_int(1) == :again
      assert Scheduler.rating_from_int(4) == :easy
      assert Scheduler.rating_from_int(0) == nil
      assert Scheduler.rating_from_int(5) == nil

      assert Scheduler.rating_from_string("1") == :again
      assert Scheduler.rating_from_string("2") == :hard
      assert Scheduler.rating_from_string("3") == :good
      assert Scheduler.rating_from_string("4") == :easy
      assert Scheduler.rating_from_string("x") == nil
    end
  end
end
