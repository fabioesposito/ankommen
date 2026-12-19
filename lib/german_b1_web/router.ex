defmodule GermanB1Web.Router do
  use GermanB1Web, :router

  pipeline :browser do
    plug :accepts, ["html"]
    plug :fetch_session
    plug :fetch_live_flash
    plug :put_root_layout, html: {GermanB1Web.Layouts, :root}
    plug :protect_from_forgery
    plug :put_secure_browser_headers
  end

  scope "/", GermanB1Web do
    pipe_through :browser

    live "/", TodayLive, :today
    live "/lernen", StudyLive, :study
    live "/hoeren", StudyLive, :listen
    live "/sprechen", StudyLive, :speak
    live "/szenarien", ScenarioLive, :index
    live "/szenarien/:slug", ScenarioLive, :show
    live "/dialoge", DialogueLive, :index
    live "/dialoge/:id", DialogueLive, :show
    live "/karten", CardsLive, :cards
    live "/fortschritt", ProgressLive, :progress
    live "/coach", CoachLive, :coach
    post "/api/transcribe", TranscribeController, :create
  end
end
