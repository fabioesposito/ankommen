defmodule GermanB1Web.CoachLive do
  use GermanB1Web, :live_view

  alias GermanB1.Coach

  @impl true
  def mount(_params, _session, socket) do
    {:ok,
     assign(socket,
       page_title: "Coach",
       configured: Coach.configured?(),
       scenarios: Coach.scenarios(),
       active: nil,
       messages: [],
       input: "",
       loading: false,
       error: nil
     )}
  end

  @impl true
  def handle_event("select_scenario", %{"id" => id}, socket) when not socket.assigns.loading do
    case Coach.get_scenario(id) do
      nil -> {:noreply, socket}
      scenario -> {:noreply, start_scenario(socket, scenario)}
    end
  end

  def handle_event("select_scenario", _params, socket), do: {:noreply, socket}

  def handle_event("change_input", %{"message" => text}, socket) do
    {:noreply, assign(socket, input: text, error: nil)}
  end

  def handle_event("change_input", _params, socket), do: {:noreply, socket}

  def handle_event("send", %{"message" => text}, socket) do
    text = String.trim(to_string(text))

    cond do
      is_nil(socket.assigns.active) or socket.assigns.loading ->
        {:noreply, socket}

      text == "" ->
        {:noreply, assign(socket, :error, "Bitte schreibe eine Nachricht.")}

      true ->
        active = socket.assigns.active
        history = socket.assigns.messages ++ [%{role: "user", content: text}]

        socket =
          socket
          |> assign(messages: history, input: "", loading: true, error: nil)
          |> start_async(:coach_reply, fn -> Coach.reply(active.id, history) end)

        {:noreply, socket}
    end
  end

  def handle_event("send", _params, socket), do: {:noreply, socket}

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

      {:noreply, assign(socket, input: input, error: nil)}
    end
  end

  def handle_event("transcript", _params, socket), do: {:noreply, socket}

  def handle_event("voice_error", params, socket) when is_map(params) do
    message =
      case params |> Map.get("message", "") |> to_string() |> String.trim() do
        "" -> "Sprachaufnahme fehlgeschlagen."
        trimmed -> trimmed
      end

    {:noreply, assign(socket, :error, message)}
  end

  def handle_event("voice_error", _params, socket) do
    {:noreply, assign(socket, :error, "Sprachaufnahme fehlgeschlagen.")}
  end

  def handle_event("reset", _params, socket) when not socket.assigns.loading do
    case socket.assigns.active do
      nil -> {:noreply, socket}
      scenario -> {:noreply, start_scenario(socket, scenario)}
    end
  end

  def handle_event("reset", _params, socket), do: {:noreply, socket}

  @impl true
  def handle_async(:coach_reply, {:ok, {:ok, content}}, socket) do
    messages = socket.assigns.messages ++ [%{role: "assistant", content: content}]

    {:noreply, assign(socket, messages: messages, loading: false, error: nil)}
  end

  def handle_async(:coach_reply, {:ok, {:error, reason}}, socket) do
    {:noreply, assign(socket, loading: false, error: Coach.error_message(reason))}
  end

  def handle_async(:coach_reply, {:exit, _reason}, socket) do
    {:noreply, assign(socket, loading: false, error: Coach.error_message(:api_error))}
  end

  defp start_scenario(socket, scenario) do
    assign(socket,
      active: scenario,
      messages: [%{role: "assistant", content: scenario.starter}],
      input: "",
      loading: false,
      error: nil
    )
  end

  defp split_correction(content) do
    case Regex.split(~r/\n\s*Korrektur:\s*/u, content, parts: 2) do
      [reply, correction] -> {String.trim(reply), String.trim(correction)}
      [reply] -> {String.trim(reply), nil}
    end
  end
end
