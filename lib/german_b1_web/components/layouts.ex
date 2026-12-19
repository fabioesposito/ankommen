defmodule GermanB1Web.Layouts do
  @moduledoc "Application shell and navigation."

  use GermanB1Web, :html

  embed_templates "layouts/*"

  @nav [
    %{key: :today, href: "/", label: "Heute", num: "01"},
    %{key: :study, href: "/lernen", label: "Lernen", num: "02"},
    %{key: :cards, href: "/karten", label: "Karten", num: "03"},
    %{key: :progress, href: "/fortschritt", label: "Fortschritt", num: "04"},
    %{key: :coach, href: "/coach", label: "Coach", num: "05"}
  ]

  attr :flash, :map, required: true
  attr :active, :atom, default: nil
  slot :inner_block, required: true

  def app(assigns) do
    assigns = assign(assigns, :nav, @nav)

    ~H"""
    <div class="shell">
      <aside class="sidebar">
        <a href="/" class="brand" aria-label="B1 Kompass Startseite">
          <span class="brand-mark">B1</span>
          <span class="brand-text">
            <strong>B1 Kompass</strong>
            <small>Deutsch in 90 Tagen</small>
          </span>
        </a>

        <nav class="nav" aria-label="Hauptnavigation">
          <a
            :for={item <- @nav}
            href={item.href}
            class={["nav-item", @active == item.key && "is-active"]}
            aria-current={if @active == item.key, do: "page"}
            data-active={to_string(@active == item.key)}
          >
            <span class="nav-num">{item.num}</span>
            <span>{item.label}</span>
          </a>
        </nav>

        <p class="sidebar-note">Behörde · Arbeit · Alltag</p>
      </aside>

      <div class="main-wrap">
        <main class="main">
          {render_slot(@inner_block)}
        </main>
        <.flash_group flash={@flash} />
      </div>
    </div>
    """
  end
end
