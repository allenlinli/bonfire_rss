defmodule Bonfire.RSS.Worker do
  use Oban.Worker, queue: :import, max_attempts: 3, unique: [period: 600]
  @impl true
  def perform(%Oban.Job{args: %{"subscription_id" => id}}), do: Bonfire.RSS.Reader.refresh(id)
end

defmodule Bonfire.RSS.Tick do
  use Bonfire.Common.ObanTick
  alias Bonfire.RSS.{Reader, Worker}

  def schedule, do: Bonfire.Common.ObanTick.reschedule(__MODULE__, next_time())
  defp next_time, do: DateTime.add(DateTime.utc_now(), 30, :minute)

  @impl true
  def run_due do
    Enum.each(Reader.ids(), fn id -> Oban.insert!(Worker.new(%{subscription_id: id})) end)
  end

  @impl true
  def next_tick_at, do: if(Reader.any?(), do: next_time())
end
