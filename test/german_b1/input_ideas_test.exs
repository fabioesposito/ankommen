defmodule GermanB1.InputIdeasTest do
  use ExUnit.Case, async: true

  alias GermanB1.InputIdeas

  test "tip/1 is deterministic per day and rotates weekly through distinct tips" do
    base = ~D[2026-12-29]
    tip = InputIdeas.tip(base)

    assert is_binary(tip)
    assert String.trim(tip) != ""
    assert InputIdeas.tip(base) == tip

    weekly = for week <- 0..5, do: InputIdeas.tip(Date.add(base, week * 7))
    assert length(Enum.uniq(weekly)) == 6
    assert hd(weekly) == tip

    assert InputIdeas.tip(Date.add(base, 7)) != tip
    assert InputIdeas.tip(Date.add(base, 42)) == tip
  end
end
