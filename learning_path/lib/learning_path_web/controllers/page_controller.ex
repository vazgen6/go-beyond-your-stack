defmodule LearningPathWeb.PageController do
  use LearningPathWeb, :controller

  def home(conn, _params) do
    render(conn, :home)
  end
end
