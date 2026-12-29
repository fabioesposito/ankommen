defmodule AnkommenWeb.DialogueLive do
  use AnkommenWeb, :live_view

  alias Ankommen.{AnswerCheck, Seed, Speech}

  @scenario_ids ~w(nachbarn alltag behoerde arbeit)

  @impl true
  def mount(params, _session, socket) do
    case Map.get(params, "id") do
      nil ->
        filter_scenario = parse_scenario(Map.get(params, "scenario"))

        scenarios =
          Seed.load_scenarios()
          |> then(fn scenarios ->
            if filter_scenario,
              do: Enum.filter(scenarios, &(&1["id"] == filter_scenario)),
              else: scenarios
          end)

        {:ok,
         assign(socket,
           page_title: "Dialoge",
           scenarios: scenarios,
           filter_scenario: filter_scenario,
           not_found: false
         )}

      id ->
        case Seed.get_dialogue(id) do
          nil ->
            {:ok,
             assign(socket,
               page_title: "Dialog",
               not_found: true,
               scenario: nil,
               dialogue: nil,
               filter_scenario: nil,
               turn_index: 0,
               input: "",
               feedback: nil,
               show_text: false,
               show_translation: false,
               completed: false,
               asr_configured: Speech.configured?()
             )}

          %{scenario: scenario, dialogue: dialogue} ->
            {:ok,
             socket
             |> assign(:page_title, dialogue["title"])
             |> assign(:scenario, scenario)
             |> assign(:dialogue, dialogue)
             |> assign(:filter_scenario, nil)
             |> assign(:not_found, false)
             |> assign(:asr_configured, Speech.configured?())
             |> reset_dialogue()}
        end
    end
  end

  @impl true
  def handle_event(event, _params, socket)
      when event in ["toggle_text", "toggle_translation", "reveal"] do
    if socket.assigns[:not_found] do
      {:noreply, socket}
    else
      case event do
        "toggle_text" ->
          {:noreply, assign(socket, :show_text, not socket.assigns.show_text)}

        "toggle_translation" ->
          {:noreply, assign(socket, :show_translation, not socket.assigns.show_translation)}

        "reveal" ->
          {:noreply, assign(socket, :show_text, true)}
      end
    end
  end

  def handle_event("transcript", %{"text" => text}, socket) do
    text = text |> to_string() |> String.trim()

    if text == "" do
      {:noreply, socket}
    else
      input =
        case String.trim(socket.assigns.input) do
          "" -> text
          existing -> existing <> " " <> text
        end

      {:noreply, assign(socket, :input, input)}
    end
  end

  def handle_event("transcript", _params, socket), do: {:noreply, socket}

  def handle_event("transcript_change", %{"transcript" => text}, socket) do
    {:noreply, assign(socket, :input, to_string(text))}
  end

  def handle_event("transcript_change", _params, socket), do: {:noreply, socket}

  def handle_event("voice_error", params, socket) when is_map(params) do
    message =
      case params |> Map.get("message", "") |> to_string() |> String.trim() do
        "" -> "Sprachaufnahme fehlgeschlagen."
        trimmed -> trimmed
      end

    {:noreply, put_flash(socket, :error, message)}
  end

  def handle_event("voice_error", _params, socket) do
    {:noreply, put_flash(socket, :error, "Sprachaufnahme fehlgeschlagen.")}
  end

  def handle_event("check_answer", %{"transcript" => text}, socket) do
    current = current_turn(socket)

    cond do
      socket.assigns[:not_found] or socket.assigns.completed ->
        {:noreply, socket}

      current == nil or current["role"] != "you" or socket.assigns.feedback != nil ->
        {:noreply, socket}

      String.trim(to_string(text)) == "" ->
        {:noreply,
         put_flash(socket, :error, "Bitte nimm zuerst etwas auf oder tippe eine Antwort.")}

      true ->
        transcript = text |> to_string() |> String.trim()
        hint = AnswerCheck.speak_hint(transcript, current["de"])
        {:noreply, assign(socket, input: transcript, feedback: Map.put(hint, :revealed, false))}
    end
  end

  def handle_event("check_answer", _params, socket), do: {:noreply, socket}

  def handle_event("reveal_answer", _params, socket) do
    current = current_turn(socket)

    if socket.assigns[:not_found] or current == nil or current["role"] != "you" or
         socket.assigns.feedback != nil do
      {:noreply, socket}
    else
      {:noreply,
       assign(socket,
         feedback: %{matched: [], missing: [], all_matched: false, revealed: true}
       )}
    end
  end

  def handle_event("next_turn", _params, socket) do
    current = current_turn(socket)

    cond do
      socket.assigns[:not_found] or socket.assigns.completed or current == nil ->
        {:noreply, socket}

      current["role"] == "partner" or socket.assigns.feedback != nil ->
        next_index = socket.assigns.turn_index + 1

        if next_index >= length(socket.assigns.dialogue["turns"]) do
          {:noreply,
           assign(socket,
             turn_index: next_index,
             completed: true,
             feedback: nil,
             input: "",
             show_text: false,
             show_translation: false
           )}
        else
          {:noreply,
           assign(socket,
             turn_index: next_index,
             feedback: nil,
             input: "",
             show_text: false,
             show_translation: false
           )}
        end

      true ->
        {:noreply, socket}
    end
  end

  def handle_event("restart", _params, socket) do
    if socket.assigns[:not_found] do
      {:noreply, socket}
    else
      {:noreply, reset_dialogue(socket)}
    end
  end

  defp parse_scenario(id) when id in @scenario_ids, do: id
  defp parse_scenario(_id), do: nil

  defp reset_dialogue(socket) do
    assign(socket,
      turn_index: 0,
      input: "",
      feedback: nil,
      show_text: false,
      show_translation: false,
      completed: false
    )
  end

  defp current_turn(socket) do
    case socket.assigns[:dialogue] do
      nil -> nil
      dialogue -> Enum.at(dialogue["turns"], socket.assigns.turn_index)
    end
  end
end
