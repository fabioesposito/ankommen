defmodule GermanB1Web.StudyLive do
  use GermanB1Web, :live_view

  alias GermanB1.{Scheduler, Study}

  @impl true
  def mount(_params, _session, socket) do
    {:ok, socket |> assign(:page_title, "Lernen") |> assign_queue()}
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

  defp assign_queue(socket) do
    now = DateTime.utc_now() |> DateTime.truncate(:second)

    queue =
      Study.build_queue(now)
      |> Enum.map(fn card ->
        %{card: card, previews: Scheduler.preview(card.state, now)}
      end)

    assign(socket,
      queue: queue,
      current: List.first(queue),
      revealed: false,
      reviews_today: Study.dashboard(now).reviews_today,
      session_counts: %{again: 0, hard: 0, good: 0, easy: 0}
    )
  end

  defp handle_rate(rating_string, socket) do
    with true <- socket.assigns.revealed,
         %{} = current <- socket.assigns.current,
         rating when not is_nil(rating) <- Scheduler.rating_from_string(rating_string) do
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

          {:noreply,
           assign(socket,
             queue: queue,
             current: List.first(queue),
             revealed: false,
             reviews_today: Study.dashboard(now).reviews_today,
             session_counts: counts
           )}

        {:error, _reason} ->
          {:noreply,
           put_flash(
             socket,
             :error,
             "Die Antwort konnte nicht gespeichert werden. Bitte versuche es erneut."
           )}
      end
    else
      _ -> {:noreply, socket}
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
