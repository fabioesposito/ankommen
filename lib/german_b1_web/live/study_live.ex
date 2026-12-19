defmodule GermanB1Web.StudyLive do
  use GermanB1Web, :live_view

  alias GermanB1.{AnswerCheck, Scheduler, Seed, Speech, Study}

  @impl true
  def mount(params, _session, socket) do
    action = Map.get(socket.assigns, :live_action, :study)
    scope = resolve_scope(action, params)
    filters = parse_filters(params)
    {page_title, scope_label, header_title, active_nav} = scope_labels(scope, filters)

    socket =
      socket
      |> assign(:page_title, page_title)
      |> assign(:scope, scope)
      |> assign(:filters, filters)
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

  defp resolve_scope(_action, _params), do: :all

  defp parse_filters(params) do
    scenario =
      case Map.get(params, "scenario") do
        nil -> nil
        "" -> nil
        "nachbarn" -> :nachbarn
        "alltag" -> :alltag
        "behoerde" -> :behoerde
        "arbeit" -> :arbeit
        _unknown -> :unknown
      end

    item_type =
      case Map.get(params, "item_type") do
        "phrase" -> :phrase
        "vocab" -> :vocab
        _ -> nil
      end

    %{scenario: scenario, item_type: item_type}
  end

  defp scope_labels(scope, %{scenario: scenario}) when scenario not in [nil] do
    title =
      case scenario do
        :unknown ->
          "Unbekannt"

        slug ->
          case Seed.get_scenario(Atom.to_string(slug)) do
            nil -> Atom.to_string(slug)
            data -> data["title"]
          end
      end

    active =
      case scope do
        {:kind, :listen} -> :listen
        {:kind, :speak} -> :speak
        _ -> :study
      end

    {"Szenario", "Szenario", "Szenario: #{title}", active}
  end

  defp scope_labels(:all, _filters), do: {"Lernen", "Lernen", "Heute üben", :study}
  defp scope_labels({:kind, :listen}, _filters), do: {"Hören", "Hören", "Hören üben", :listen}

  defp scope_labels({:kind, :speak}, _filters),
    do: {"Sprechen", "Sprechen", "Sprechen üben", :speak}

  defp queue_opts(scope, filters) do
    base =
      case scope do
        {:kind, kind} -> [kind: kind]
        _ -> []
      end

    base =
      if filters.scenario in [:nachbarn, :alltag, :behoerde, :arbeit] do
        base ++ [scenario: filters.scenario]
      else
        base
      end

    if filters.item_type do
      base ++ [item_type: filters.item_type]
    else
      base
    end
  end

  defp assign_queue(socket) do
    now = DateTime.utc_now() |> DateTime.truncate(:second)

    profile_id = socket.assigns.current_profile.id

    queue =
      if socket.assigns.filters.scenario == :unknown do
        []
      else
        Study.build_queue(
          profile_id,
          now,
          queue_opts(socket.assigns.scope, socket.assigns.filters)
        )
        |> Enum.map(fn card ->
          %{card: card, previews: Scheduler.preview(card.state, now)}
        end)
      end

    assign(socket,
      queue: queue,
      current: List.first(queue),
      revealed: false,
      reviews_today: Study.dashboard(profile_id, now).reviews_today,
      session_counts: %{again: 0, hard: 0, good: 0, easy: 0},
      listen_miss: nil,
      speak_hint: nil,
      transcript: ""
    )
  end

  defp handle_rate(rating_string, socket) do
    with true <- socket.assigns.revealed,
         %{} = current <- socket.assigns.current,
         rating when not is_nil(rating) <- Scheduler.rating_from_string(rating_string),
         true <- socket.assigns.listen_miss == nil or rating == :again do
      {:noreply, rate_current(current, rating, socket)}
    else
      _ -> {:noreply, socket}
    end
  end

  defp rate_current(current, rating, socket) do
    now = DateTime.utc_now() |> DateTime.truncate(:second)

    case Study.review_card(socket.assigns.current_profile.id, current.card.id, rating, now) do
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
          reviews_today: Study.dashboard(socket.assigns.current_profile.id, now).reviews_today,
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

  defp card_scenario_title(%{scenario: scenario}) do
    slug = Atom.to_string(scenario)

    case Seed.get_scenario(slug) do
      nil -> slug
      data -> data["title"]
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
