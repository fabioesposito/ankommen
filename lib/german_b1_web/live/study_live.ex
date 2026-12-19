defmodule GermanB1Web.StudyLive do
  use GermanB1Web, :live_view

  alias GermanB1.{AnswerCheck, Grammar, Scheduler, Speech, Study}

  @impl true
  def mount(params, _session, socket) do
    action = Map.get(socket.assigns, :live_action, :study)
    scope = resolve_scope(action, params)
    {page_title, scope_label, header_title, active_nav} = scope_labels(scope)

    socket =
      socket
      |> assign(:page_title, page_title)
      |> assign(:scope, scope)
      |> assign(:scope_label, scope_label)
      |> assign(:header_title, header_title)
      |> assign(:active_nav, active_nav)
      |> assign(:asr_configured, Speech.configured?())
      |> assign(:listen_miss, nil)
      |> assign(:speak_hint, nil)
      |> assign(:transcript, "")
      |> assign_queue()

    {:ok, socket}
  end

  @impl true
  def handle_event("reveal", _params, socket) do
    if socket.assigns.current != nil and not socket.assigns.revealed do
      {:noreply, assign(socket, :revealed, true)}
    else
      {:noreply, socket}
    end
  end

  def handle_event("rate", %{"rating" => rating}, socket), do: handle_rate(rating, socket)
  def handle_event("rate", _params, socket), do: {:noreply, socket}

  def handle_event("check_listen", %{"answer" => text}, socket) do
    current = socket.assigns.current

    if current != nil and current.card.kind == :listen and not socket.assigns.revealed and
         is_nil(socket.assigns.listen_miss) do
      text = to_string(text)

      if AnswerCheck.dictation_correct?(text, current.card.answer) do
        {:noreply, rate_current(current, :good, socket)}
      else
        miss = %{
          input: text,
          expected: current.card.answer,
          diff: AnswerCheck.diff_tokens(current.card.answer, text)
        }

        {:noreply, assign(socket, revealed: true, listen_miss: miss)}
      end
    else
      {:noreply, socket}
    end
  end

  def handle_event("check_listen", _params, socket), do: {:noreply, socket}

  def handle_event("check_speak", %{"transcript" => text}, socket) do
    current = socket.assigns.current
    transcript = text |> to_string() |> String.trim()

    cond do
      current == nil or current.card.kind != :speak or socket.assigns.revealed ->
        {:noreply, socket}

      transcript == "" ->
        {:noreply, put_flash(socket, :error, "Bitte nimm zuerst etwas auf.")}

      true ->
        hint = AnswerCheck.speak_hint(transcript, current.card.answer)

        {:noreply, assign(socket, revealed: true, transcript: transcript, speak_hint: hint)}
    end
  end

  def handle_event("check_speak", _params, socket), do: {:noreply, socket}

  def handle_event("transcript", %{"text" => text}, socket) do
    text = text |> to_string() |> String.trim()

    if text == "" do
      {:noreply, socket}
    else
      transcript =
        case String.trim(socket.assigns.transcript) do
          "" -> text
          existing -> existing <> " " <> text
        end

      {:noreply, assign(socket, :transcript, transcript)}
    end
  end

  def handle_event("transcript", _params, socket), do: {:noreply, socket}

  def handle_event("transcript_change", %{"transcript" => text}, socket) do
    {:noreply, assign(socket, :transcript, to_string(text))}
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

  def handle_event("handle_key", %{"key" => key}, socket) do
    cond do
      socket.assigns.current != nil and not socket.assigns.revealed and key in [" ", "Enter"] ->
        {:noreply, assign(socket, :revealed, true)}

      socket.assigns.revealed and key in ["1", "2", "3", "4"] ->
        handle_rate(key, socket)

      true ->
        {:noreply, socket}
    end
  end

  def handle_event("handle_key", _params, socket), do: {:noreply, socket}

  def handle_event("restart", _params, socket) do
    {:noreply, assign_queue(socket)}
  end

  defp resolve_scope(:listen, _params), do: {:kind, :listen}
  defp resolve_scope(:speak, _params), do: {:kind, :speak}

  defp resolve_scope(_action, %{"grammatik" => slug}) when is_binary(slug) and slug != "" do
    {:grammar_topic, slug}
  end

  defp resolve_scope(_action, _params), do: :all

  defp scope_labels(:all), do: {"Lernen", "Lernen", "Heute üben", :study}
  defp scope_labels({:kind, :listen}), do: {"Hören", "Hören", "Hören üben", :listen}
  defp scope_labels({:kind, :speak}), do: {"Sprechen", "Sprechen", "Sprechen üben", :speak}

  defp scope_labels({:grammar_topic, slug}) do
    title =
      case Grammar.get(slug) do
        nil -> slug
        topic -> topic["title"]
      end

    {"Grammatik", "Grammatik", "Grammatik: #{title}", :study}
  end

  defp queue_opts(:all), do: []

  defp queue_opts({:kind, kind}), do: [kind: kind]
  defp queue_opts({:grammar_topic, slug}), do: [grammar_topic: slug]

  defp assign_queue(socket) do
    now = DateTime.utc_now() |> DateTime.truncate(:second)

    queue =
      Study.build_queue(now, queue_opts(socket.assigns.scope))
      |> Enum.map(fn card ->
        %{card: card, previews: Scheduler.preview(card.state, now)}
      end)

    assign(socket,
      queue: queue,
      current: List.first(queue),
      revealed: false,
      reviews_today: Study.dashboard(now).reviews_today,
      session_counts: %{again: 0, hard: 0, good: 0, easy: 0},
      listen_miss: nil,
      speak_hint: nil,
      transcript: ""
    )
  end

  defp handle_rate(rating_string, socket) do
    with true <- socket.assigns.revealed,
         %{} = current <- socket.assigns.current,
         rating when not is_nil(rating) <- Scheduler.rating_from_string(rating_string) do
      {:noreply, rate_current(current, rating, socket)}
    else
      _ -> {:noreply, socket}
    end
  end

  defp rate_current(current, rating, socket) do
    now = DateTime.utc_now() |> DateTime.truncate(:second)

    case Study.review_card(current.card.id, rating, now) do
      {:ok, updated_card} ->
        rest = tl(socket.assigns.queue)

        queue =
          if updated_card.state.state == :learning do
            rest ++
              [
                %{
                  card: updated_card,
                  previews: Scheduler.preview(updated_card.state, now)
                }
              ]
          else
            rest
          end

        counts = Map.update!(socket.assigns.session_counts, rating, &(&1 + 1))

        assign(socket,
          queue: queue,
          current: List.first(queue),
          revealed: false,
          reviews_today: Study.dashboard(now).reviews_today,
          session_counts: counts,
          listen_miss: nil,
          speak_hint: nil,
          transcript: ""
        )

      {:error, _reason} ->
        put_flash(
          socket,
          :error,
          "Die Antwort konnte nicht gespeichert werden. Bitte versuche es erneut."
        )
    end
  end

  defp rating_label(:again), do: "Nochmal"
  defp rating_label(:hard), do: "Schwer"
  defp rating_label(:good), do: "Gut"
  defp rating_label(:easy), do: "Einfach"

  defp rating_key(:again), do: "1"
  defp rating_key(:hard), do: "2"
  defp rating_key(:good), do: "3"
  defp rating_key(:easy), do: "4"

  defp session_total(counts), do: Enum.sum(Map.values(counts))
end
