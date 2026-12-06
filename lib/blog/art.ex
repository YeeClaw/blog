defmodule Blog.Art do
  @moduledoc """
  The ascii art a post can show: the ascii.rest text pieces vendored in
  `assets/vendor/ascii-rest/pieces`. The list is read at compile time, so
  the editor offers exactly the pieces `assets/js/art.js` can play.
  """

  @pieces_dir Path.expand("../../assets/vendor/ascii-rest/pieces", __DIR__)

  @type piece :: %{
          name: String.t(),
          category: String.t(),
          note: String.t(),
          cols: pos_integer(),
          rows: pos_integer()
        }

  # Each piece starts with `export const meta = {...};`. Only that block is
  # searched, so a `cols:` deeper in the piece's code can't be mistaken for it.
  read = fn path, source ->
    [meta] = Regex.run(~r/^export const meta = \{.*?^\};/ms, source)

    field = fn key, default ->
      case Regex.run(~r/^    #{key}:\s*("([^"]*)"|(\d+)),?$/m, meta) do
        [_, _, "", number] -> String.to_integer(number)
        [_, _, string] -> string
        nil -> default
      end
    end

    %{
      name: Path.basename(path, ".js"),
      category: field.("category", "other"),
      note: field.("note", ""),
      cols: field.("cols", 80),
      rows: field.("rows", 24)
    }
  end

  @pieces @pieces_dir
          |> Path.join("*.js")
          |> Path.wildcard()
          |> Enum.sort()
          |> Enum.map(fn path ->
            @external_resource path
            read.(path, File.read!(path))
          end)

  @by_name Map.new(@pieces, &{&1.name, &1})

  @doc "Every piece, by name."
  @spec pieces() :: [piece()]
  def pieces, do: @pieces

  @doc "The piece called `name`, or nil."
  @spec get(String.t() | nil) :: piece() | nil
  def get(name), do: Map.get(@by_name, name)

  @doc "Every piece's name."
  @spec names() :: [String.t()]
  def names, do: Map.keys(@by_name)

  @doc """
  The pieces as select options grouped by category, for `<.input type="select">`.
  """
  @spec grouped_options() :: [{String.t(), [{String.t(), String.t()}]}]
  def grouped_options do
    @pieces
    |> Enum.group_by(& &1.category)
    |> Enum.sort_by(fn {category, _} -> category end)
    |> Enum.map(fn {category, pieces} -> {category, Enum.map(pieces, &{&1.name, &1.name})} end)
  end
end
