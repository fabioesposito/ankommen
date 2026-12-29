defmodule AnkommenWeb.Router do
  use AnkommenWeb, :router

  pipeline :browser do
    plug :accepts, ["html"]
    plug :fetch_session
    plug :fetch_live_flash
    plug :put_root_layout, html: {AnkommenWeb.Layouts, :root}
    plug :protect_from_forgery
    plug :put_secure_browser_headers
  end

  scope "/", AnkommenWeb do
    pipe_through :browser

    get "/profil", ProfileController, :index
    post "/profil", ProfileController, :create
    post "/profil/select", ProfileController, :select
    post "/profil/:id/rename", ProfileController, :rename

    live_session :app, on_mount: [{AnkommenWeb.ProfileAuth, :require_profile}] do
      live "/", TodayLive, :today
      live "/missionen", MissionsLive, :index
      live "/missionen/:id", MissionLive, :show
      live "/toene", TonesLive, :tones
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
    end

    get "/uploads/:file", UploadController, :show
    post "/api/transcribe", TranscribeController, :create
  end
end
