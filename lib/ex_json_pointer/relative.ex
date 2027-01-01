defmodule ExJSONPointer.Relative do
  @moduledoc false

  @error_not_found {:error, "not found"}
  @error_syntax {:error, "invalid relative JSON pointer syntax"}

  def valid_relative_json_pointer?(pointer) do
    case parse_relative_json_pointer(pointer) do
      {:ok, {_prefix, _index_delta, {:pointer, json_pointer}}} ->
        ExJSONPointer.RFC6901.valid_json_pointer?(json_pointer)

      {:ok, _parsed} ->
        true

      {:error, _} ->
        false
    end
  end

  def resolve(_document, "", _relative) do
    # Refer https://datatracker.ietf.org/doc/html/draft-hha-relative-json-pointer-00#section-4
    # If the current referenced value is the root of the document, then evaluation fails.
    @error_not_found
  end

  def resolve(document, start_json_pointer, relative_pointer) do
    case parse_relative_json_pointer(relative_pointer) do
      {:ok, {prefix, _index_delta, _suffix} = relative} ->
        document
        |> ExJSONPointer.RFC6901.relative_context(start_json_pointer, prefix)
        |> resolve_from_context(relative)

      {:error, _} = relative_error ->
        preserve_start_error_precedence(document, start_json_pointer, relative_error)
    end
  end

  defp preserve_start_error_precedence(document, start_json_pointer, relative_error) do
    case ExJSONPointer.RFC6901.resolve(document, start_json_pointer) do
      {:error, _} = start_error -> start_error
      {:ok, _start} -> relative_error
    end
  end

  defp parse_relative_json_pointer(pointer) do
    # A final LF is token data after a slash, but must not be ignored after a number or #.
    relative_json_pointer_regex = ~r/\A(0|[1-9][0-9]*)([+-](?:0|[1-9][0-9]*))?(?:(\/.*)|(#))?\z/s
    case Regex.run(relative_json_pointer_regex, pointer, capture: :all_but_first) do
      nil ->
        @error_syntax

      captures ->
        [prefix, index_manipulation, json_pointer, hash_ending] =
          captures ++ List.duplicate("", 4 - length(captures))

        {:ok,
         {String.to_integer(prefix), parse_index_delta(index_manipulation),
          parse_suffix(json_pointer, hash_ending)}}
    end
  end

  defp parse_index_delta(""), do: nil
  defp parse_index_delta(index_manipulation), do: String.to_integer(index_manipulation)

  defp parse_suffix(_json_pointer, "#"), do: :hash
  defp parse_suffix("", _hash_ending), do: :value
  defp parse_suffix(json_pointer, _hash_ending), do: {:pointer, json_pointer}

  defp resolve_from_context({:error, _} = error, _relative), do: error

  defp resolve_from_context({:ok, context}, {_prefix, nil, suffix}) do
    resolve_target(context, suffix)
  end

  defp resolve_from_context({:ok, context}, {_prefix, index_delta, suffix}) do
    resolve_adjusted_target(context, index_delta, suffix)
  end

  defp resolve_target({:node, value, _parent, _ref_token}, :value), do: {:ok, value}
  defp resolve_target({:root, value}, :value), do: {:ok, value}

  defp resolve_target({:node, value, _parent, _ref_token}, {:pointer, pointer}) do
    resolve_down(value, pointer)
  end

  defp resolve_target({:root, value}, {:pointer, pointer}) do
    resolve_down(value, pointer)
  end

  defp resolve_target({:node, _value, parent, ref_token}, :hash) when is_list(parent) do
    parse_index(ref_token)
  end

  defp resolve_target({:node, _value, _parent, ref_token}, :hash), do: {:ok, ref_token}
  defp resolve_target(_context, _suffix), do: @error_not_found

  defp resolve_adjusted_target({:node, _value, parent, ref_token}, index_delta, suffix)
       when is_list(parent) do
    with {:ok, current_index} <- parse_index(ref_token),
         adjusted_index when adjusted_index >= 0 <- current_index + index_delta,
         {:ok, value} <- Enum.fetch(parent, adjusted_index) do
      resolve_adjusted_value(value, adjusted_index, suffix)
    else
      adjusted_index when is_integer(adjusted_index) and adjusted_index < 0 -> @error_syntax
      :error -> @error_not_found
      {:error, _} = error -> error
    end
  end

  defp resolve_adjusted_target(_context, _index_delta, _suffix), do: @error_syntax

  defp resolve_adjusted_value(_value, adjusted_index, :hash), do: {:ok, adjusted_index}
  defp resolve_adjusted_value(value, _adjusted_index, :value), do: {:ok, value}

  defp resolve_adjusted_value(value, _adjusted_index, {:pointer, pointer}) do
    resolve_down(value, pointer)
  end

  defp resolve_down(value, pointer) when is_map(value) or is_list(value) do
    ExJSONPointer.RFC6901.resolve(value, pointer)
  end

  defp resolve_down(_value, _pointer), do: @error_not_found

  defp parse_index(token) do
    case Integer.parse(token) do
      {index, ""} -> {:ok, index}
      _ -> @error_syntax
    end
  end
end
