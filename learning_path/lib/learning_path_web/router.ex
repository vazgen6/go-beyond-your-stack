defmodule LearningPathWeb.Router do
  use LearningPathWeb, :router

  pipeline :browser do
    plug :accepts, ["html"]
    plug :fetch_session
    plug :fetch_live_flash
    plug :put_root_layout, html: {LearningPathWeb.Layouts, :root}
    plug :protect_from_forgery
    plug :put_secure_browser_headers
  end

  pipeline :api do
    plug :accepts, ["json"]
  end

  scope "/", LearningPathWeb do
    pipe_through :browser

    live "/", ProfileLive.Index, :index
    live "/profiles/:id", ProfileLive.Show, :show
    live "/profiles/:id/gap", GapLive, :show
    live "/profiles/:id/path", PathLive, :show
  end

  # Other scopes may use custom stacks.
  # scope "/api", LearningPathWeb do
  #   pipe_through :api
  # end
end
