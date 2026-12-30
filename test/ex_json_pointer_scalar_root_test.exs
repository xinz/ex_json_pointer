defmodule ExJSONPointer.ScalarRootTest do
  use ExUnit.Case, async: true

  @roots [true, false, nil, 42, 1.5, "text"]
  @missing {:error, "not found"}
  @invalid {:error, "invalid JSON pointer syntax"}

  test "plain and compiled pointers distinguish scalar roots from missing children" do
    for pointer <- ["", "#", "/", "#/", "/foo", "#%2Ffoo", "#%2ffoo", "#/x/y"] do
      assert {:ok, compiled} = ExJSONPointer.compile(pointer)

      for root <- @roots do
        expected = if pointer in ["", "#"], do: {:ok, root}, else: @missing
        assert ExJSONPointer.resolve(root, pointer) === expected
        assert ExJSONPointer.resolve_compiled(root, compiled) === expected
      end
    end
  end

  test "invalid syntax takes precedence over missing children" do
    assert ExJSONPointer.compile("#bad") == @invalid

    for root <- @roots do
      assert ExJSONPointer.resolve(root, "#bad") == @invalid
    end
  end

  test "shared prefixes and sparse batches give the same scalar lookup semantics" do
    mixed = ["", "#", "#/", "#%2Ffoo", "/a/b", "/a/c", "#bad"]
    sparse = Enum.map(1..10, &"/k#{&1}")

    for root <- @roots, pointers <- [mixed, sparse] do
      expected =
        Map.new(pointers, fn
          pointer when pointer in ["", "#"] -> {pointer, {:ok, root}}
          "#bad" -> {"#bad", @invalid}
          pointer -> {pointer, @missing}
        end)

      assert ExJSONPointer.batch_resolve(root, pointers) === expected

      results = ExJSONPointer.batch_resolve_reduce(root, pointers, [], &[{&1, &2} | &3])
      assert length(results) == length(pointers)
      assert Map.new(results) === expected
    end
  end

  test "empty keys, null array elements and nested scalars retain their meaning" do
    assert {:ok, false} = ExJSONPointer.resolve(%{"" => false}, "#/")
    assert {:ok, nil} = ExJSONPointer.resolve([nil], "/0")
    assert ExJSONPointer.resolve(%{"x" => false}, "#/x/child") == @missing
  end
end
