defmodule Ankommen.InputIdeas do
  @moduledoc "One rotating weekly input suggestion."

  @tips [
    "Diese Woche: eine Folge einer Serie auf Deutsch mit deutschen Untertiteln.",
    "Diese Woche: einen kurzen deutschen Podcast auf dem Weg zur Arbeit hören.",
    "Diese Woche: ein YouTube-Video auf Deutsch zu einem Thema, das dich interessiert.",
    "Diese Woche: die Tagesschau oder eine lokale Nachrichtensendung auf Deutsch schauen.",
    "Diese Woche: eine Kinderserie oder Zeichentrickserie auf Deutsch schauen.",
    "Diese Woche: einen Film auf Deutsch ohne Untertitel probieren."
  ]

  def tip(%Date{} = date) do
    index = rem(div(Date.to_gregorian_days(date), 7), length(@tips))
    Enum.at(@tips, index)
  end
end
