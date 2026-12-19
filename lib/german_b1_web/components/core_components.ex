defmodule GermanB1Web.CoreComponents do
  @moduledoc "Small custom UI components for the B1 Kompass shell."

  use Phoenix.Component

  alias Phoenix.LiveView.JS

  attr :kind, :atom, values: [:info, :error], required: true
  attr :flash, :map, required: true

  def flash(assigns) do
    ~H"""
    <div
      :if={msg = Phoenix.Flash.get(@flash, @kind)}
      id={"flash-#{@kind}"}
      class={"flash flash-#{@kind}"}
      role="alert"
    >
      <span>{msg}</span>
      <button
        type="button"
        class="flash-close"
        aria-label="Schließen"
        phx-click={JS.push("lv:clear-flash", value: %{key: @kind}) |> JS.hide(to: "#flash-#{@kind}")}
      >
        &times;
      </button>
    </div>
    """
  end

  attr :flash, :map, required: true

  def flash_group(assigns) do
    ~H"""
    <div id="flash-group" class="flash-group" aria-live="polite">
      <.flash kind={:info} flash={@flash} />
      <.flash kind={:error} flash={@flash} />
    </div>
    """
  end
end
