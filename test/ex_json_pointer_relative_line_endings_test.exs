defmodule ExJSONPointer.RelativeLineEndingsTest do
  use ExUnit.Case, async: true

  @syntax_error {:error, "invalid relative JSON pointer syntax"}

  test "a final LF selects the exact member, not its shorter sibling" do
    doc = %{"root" => %{"a" => "plain", "a\n" => "ends in LF"}}
    assert ExJSONPointer.valid_relative_json_pointer?("0/a\n")
    assert {:ok, "plain"} = ExJSONPointer.resolve(doc, "/root", "0/a")
    assert {:ok, "ends in LF"} = ExJSONPointer.resolve(doc, "/root", "0/a\n")

    without_lf = %{"root" => %{"a" => "plain"}}
    assert {:error, "not found"} = ExJSONPointer.resolve(without_lf, "/root", "0/a\n")
  end

  test "control characters in tokens survive validation and resolution" do
    for key <- ["foo\0bar\n\tbaz", "a\nb", "\n", "a\r\nb", "a\r\n", "a\n\n", "😎\n中"] do
      pointer = "0/" <> key
      doc = %{"root" => %{key => 42}}
      assert ExJSONPointer.valid_relative_json_pointer?(pointer)
      assert {:ok, 42} = ExJSONPointer.resolve(doc, "/root", pointer)
    end
  end

  test "line endings are invalid outside a slash-prefixed suffix" do
    doc = %{"root" => [1, 2]}

    for pointer <- ["0\n", "1\n", "0#\n", "0+1\n", "0+1#\n", "0-1\n", "0\r\n", "0\n/a"] do
      refute ExJSONPointer.valid_relative_json_pointer?(pointer)
      assert ExJSONPointer.resolve(doc, "/root/0", pointer) == @syntax_error
    end
  end

  test "start-pointer errors take precedence over a malformed relative pointer" do
    doc = %{"root" => [1, 2]}
    assert {:error, "not found"} = ExJSONPointer.resolve(doc, "/missing", "0\n")
    assert {:error, "invalid JSON pointer syntax"} = ExJSONPointer.resolve(doc, "bad", "0#\n")
  end

  test "index adjustments and escaped tokens work across line breaks" do
    doc = %{"rows" => [%{"first" => 1}, %{"a\n/b~" => 2}]}
    assert ExJSONPointer.valid_relative_json_pointer?("0+1/a\n~1b~0")
    assert {:ok, 2} = ExJSONPointer.resolve(doc, "/rows/0", "0+1/a\n~1b~0")
    assert {:ok, 1} = ExJSONPointer.resolve(doc, "/rows/1", "0-1/first")
    assert {:ok, 1} = ExJSONPointer.resolve(doc, "/rows/0", "0+1#")

    for pointer <- ["01/a", "0+01/a", "0/a\n~2", "0/a\n~", "0#/a", "0##"] do
      refute ExJSONPointer.valid_relative_json_pointer?(pointer)
    end
  end

  test "the hash operator is distinct from a literal hash in a token" do
    doc = %{"root" => %{"#" => 1, "#key" => 2, "key#" => 3, "#\n" => %{"#key" => 4}}}

    cases = [{"0#", "root"}, {"0/#", 1}, {"0/#key", 2}, {"0/key#", 3}, {"0/#\n/#key", 4}]

    for {pointer, value} <- cases do
      assert ExJSONPointer.valid_relative_json_pointer?(pointer)
      assert {:ok, ^value} = ExJSONPointer.resolve(doc, "/root", pointer)
    end
  end
end
