defmodule AnkommenWeb.TonesLive do
  use AnkommenWeb, :live_view

  alias Ankommen.SoundDrill

  @impl true
  def mount(_params, _session, socket) do
    date = Date.utc_today()
    drill = SoundDrill.drill(socket.assigns.current_profile.id, date)

    {:ok,
     assign(socket,
       page_title: "Töne",
       date: date,
       drill: drill,
       pair_index: 0,
       current_pair: List.first(drill.pairs),
       answered: nil,
       feedback: nil
     )}
  end

  @impl true
  def handle_event("answer_pair", %{"choice" => choice}, socket)
      when choice in ["a", "b"] do
    pair = socket.assigns.current_pair

    if pair == nil or socket.assigns.answered != nil do
      {:noreply, socket}
    else
      target = SoundDrill.target_choice(pair, socket.assigns.date)
      feedback = if choice == target, do: :correct, else: :wrong
      {:noreply, assign(socket, answered: choice, feedback: feedback)}
    end
  end

  def handle_event("answer_pair", _params, socket), do: {:noreply, socket}

  def handle_event("next_pair", _params, socket) do
    next_index = socket.assigns.pair_index + 1
    next_pair = Enum.at(socket.assigns.drill.pairs, next_index)

    {:noreply,
     assign(socket,
       pair_index: next_index,
       current_pair: next_pair,
       answered: nil,
       feedback: nil
     )}
  end

  def handle_event("restart", _params, socket) do
    {:noreply,
     assign(socket,
       pair_index: 0,
       current_pair: List.first(socket.assigns.drill.pairs),
       answered: nil,
       feedback: nil
     )}
  end
end
