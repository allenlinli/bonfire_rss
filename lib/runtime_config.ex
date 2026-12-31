defmodule Bonfire.RSS.RuntimeConfig do
  use Bonfire.Common.Localise

  @behaviour Bonfire.Common.ConfigModule
  def config_module, do: true

  @doc """
  NOTE: you can override this default config in your app's `runtime.exs`, by placing similarly-named config keys below the `Bonfire.Common.Config.LoadExtensionsConfig.load_configs()` line
  """
  def config do
    import Config

    handler = Bonfire.Social.Feeds.LiveHandler

    if Code.ensure_loaded?(handler) and function_exported?(handler, :home_mixer, 0) do
      config :bonfire_ui_social, :home_mixer, Bonfire.RSS.Home
    end
  end
end
