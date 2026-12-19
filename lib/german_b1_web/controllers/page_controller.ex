defmodule GermanB1Web.PageController do
  use GermanB1Web, :controller

  def home(conn, _params) do
    render(conn, :home)
  end
end
