defmodule Ankommen.Scheduler do
  @moduledoc "Pure Anki-style SM-2 variant scheduler."

  import Kernel, except: [apply: 3]

  @day_seconds 86_400
  @ratings [:again, :hard, :good, :easy]

  def new_state do
    %{
      state: :new,
      due_at: nil,
      interval_days: 0,
      ease: 2.5,
      repetitions: 0,
      lapses: 0,
      step: 0
    }
  end

  def apply(state, rating, %DateTime{} = now) when rating in @ratings do
    base = %{
      state: state.state,
      due_at: state.due_at,
      interval_days: state.interval_days,
      ease: state.ease,
      repetitions: state.repetitions,
      lapses: state.lapses,
      step: state.step
    }

    case {state.state, rating} do
      {:new, :again} ->
        %{base | state: :learning, step: 0, interval_days: 0, due_at: at_minutes(now, 1)}

      {:new, :hard} ->
        %{base | state: :learning, step: 0, interval_days: 0, due_at: at_minutes(now, 6)}

      {:new, :good} ->
        %{base | state: :learning, step: 1, interval_days: 0, due_at: at_minutes(now, 10)}

      {:new, :easy} ->
        graduate(base, 4, now)

      {:learning, rating} ->
        apply_learning(base, rating, now)

      {:review, :again} ->
        %{
          base
          | state: :learning,
            step: 0,
            interval_days: max(1, round(base.interval_days * 0.2)),
            ease: max(1.3, base.ease - 0.2),
            lapses: base.lapses + 1,
            due_at: at_minutes(now, 1)
        }

      {:review, :hard} ->
        interval = max(1, round(base.interval_days * 1.2))

        %{
          base
          | state: :review,
            step: 0,
            interval_days: interval,
            ease: max(1.3, base.ease - 0.15),
            repetitions: base.repetitions + 1,
            due_at: at_days(now, interval)
        }

      {:review, :good} ->
        interval = max(1, round(base.interval_days * base.ease))

        %{
          base
          | state: :review,
            step: 0,
            interval_days: interval,
            repetitions: base.repetitions + 1,
            due_at: at_days(now, interval)
        }

      {:review, :easy} ->
        interval = max(1, round(base.interval_days * base.ease * 1.3))

        %{
          base
          | state: :review,
            step: 0,
            interval_days: interval,
            ease: base.ease + 0.15,
            repetitions: base.repetitions + 1,
            due_at: at_days(now, interval)
        }
    end
  end

  def preview(state, now) do
    Map.new(@ratings, fn rating ->
      next = apply(state, rating, now)
      {rating, format_delay(DateTime.diff(next.due_at, now, :second))}
    end)
  end

  def rating_value(:again), do: 1
  def rating_value(:hard), do: 2
  def rating_value(:good), do: 3
  def rating_value(:easy), do: 4

  def rating_from_int(1), do: :again
  def rating_from_int(2), do: :hard
  def rating_from_int(3), do: :good
  def rating_from_int(4), do: :easy
  def rating_from_int(_), do: nil

  def rating_from_string(value) when is_binary(value) do
    case Integer.parse(value) do
      {int, ""} -> rating_from_int(int)
      _ -> nil
    end
  end

  def rating_from_string(_), do: nil

  defp apply_learning(base, :again, now) do
    %{base | state: :learning, step: 0, due_at: at_minutes(now, 1)}
  end

  defp apply_learning(%{step: 0} = base, :hard, now) do
    %{base | state: :learning, step: 0, due_at: at_minutes(now, 6)}
  end

  defp apply_learning(%{step: 1} = base, :hard, now) do
    %{base | state: :learning, step: 1, due_at: at_minutes(now, 10)}
  end

  defp apply_learning(%{step: 0} = base, :good, now) do
    %{base | state: :learning, step: 1, due_at: at_minutes(now, 10)}
  end

  defp apply_learning(%{step: 1, interval_days: interval} = base, :good, now) do
    graduate(base, max(1, interval), now)
  end

  defp apply_learning(%{interval_days: interval} = base, :easy, now) do
    graduate(base, max(4, interval), now)
  end

  defp graduate(base, interval, now) do
    %{
      base
      | state: :review,
        step: 0,
        interval_days: interval,
        repetitions: base.repetitions + 1,
        due_at: at_days(now, interval)
    }
  end

  defp at_minutes(now, minutes), do: DateTime.add(now, minutes * 60, :second)
  defp at_days(now, days), do: DateTime.add(now, days * @day_seconds, :second)

  defp format_delay(seconds) when seconds < @day_seconds do
    "#{max(1, round(seconds / 60))} Min"
  end

  defp format_delay(seconds) do
    case round(seconds / @day_seconds) do
      1 -> "1 Tag"
      days -> "#{days} Tage"
    end
  end
end
