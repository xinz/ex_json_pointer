# ExJSONPointer

[![hex.pm version](https://img.shields.io/hexpm/v/ex_json_pointer.svg?v=1)](https://hex.pm/packages/ex_json_pointer)

<!-- MDOC !-->

An Elixir implementation of [RFC 6901](https://datatracker.ietf.org/doc/html/rfc6901) JSON Pointer for locating specific values within JSON documents, with support for [Relative JSON Pointer](https://datatracker.ietf.org/doc/html/draft-hha-relative-json-pointer-00).

## Usage

A JSON Pointer can be written as a JSON string representation:

```elixir
iex> ExJSONPointer.resolve(%{"a" => %{"b" => %{"c" => "hello"}}}, "/a/b/c")
{:ok, "hello"}

iex> ExJSONPointer.resolve(%{"a" => %{"b" => %{"c" => [1, 2, 3]}}}, "/a/b/c/2")
{:ok, 3}

iex> ExJSONPointer.resolve(%{"a" => [%{"b" => %{"c" => [1, 2]}}, 2, 3]}, "/a/0/b/c/1")
{:ok, 2}

iex> ExJSONPointer.resolve(%{"k" => 0, "k#" => 7}, "/k#")
{:ok, 7}
```

or as a URI fragment identifier representation:

```elixir
iex> ExJSONPointer.resolve(%{"a" => %{"b" => %{"c" => "hello"}}}, "#/a/b/c")
{:ok, "hello"}

iex> ExJSONPointer.resolve(%{"a+b" => 1, "a b" => 2}, "#/a+b")
{:ok, 1}

iex> ExJSONPointer.resolve(%{"k" => 0, "k#" => 7}, "#/k%23")
{:ok, 7}

iex> ExJSONPointer.resolve(%{"$defs" => %{"%2F" => "single-pass"}}, "#%2f$defs%2F%252F")
{:ok, "single-pass"}
```

URI fragment pointers follow RFC 6901 §6 single-pass URI fragment decoding semantics:
- `+` remains `+` (not treated as a space).
- Percent-encoded leading slashes (`#%2F...` and `#%2f...`) are supported without double-decoding sequences such as `%252F`.
- `#` inside reference tokens is treated literally (`"/k#"` or `"#/k%23"`). For key/index lookup, use Relative JSON Pointer (`ExJSONPointer.resolve/3` with `"0#"`).

When a pointer references a `nil` value, `resolve/2` returns `{:ok, nil}`:

```elixir
iex> ExJSONPointer.resolve(%{"a" => %{"b" => nil}}, "/a/b")
{:ok, nil}
```

When a pointer references a nonexistent value:

```elixir
iex> ExJSONPointer.resolve(%{"a" => %{"b" => %{"c" => "hello"}}}, "/a/b/d")
{:error, "not found"}

iex> ExJSONPointer.resolve(%{"a" => %{"b" => %{"c" => [1, 2, 3]}}}, "#/a/b/c/4")
{:error, "not found"}
```

JSON pointers with empty reference tokens (see the JSON Schema Test Suite draft 2020-12 [`$ref` test case](https://github.com/json-schema-org/JSON-Schema-Test-Suite/blob/main/tests/draft2020-12/ref.json#L1023)):

```elixir
iex> ExJSONPointer.resolve(%{"" => %{"" => 1}}, "/")
{:ok, %{"" => 1}}

iex> ExJSONPointer.resolve(%{"" => %{"" => 1}}, "//")
{:ok, 1}

iex> ExJSONPointer.resolve(%{"" => %{"" => 1, "b" => %{"" => 2}}}, "//b/")
{:ok, 2}

iex> ExJSONPointer.resolve(%{"" => %{"" => 1, "b" => %{"" => 2}}}, "//b///")
{:error, "not found"}
```

Invalid JSON pointer syntax:

```elixir
iex> ExJSONPointer.resolve(%{"a" => %{"b" => %{"c" => [1, 2, 3]}}}, "a/b")
{:error, "invalid JSON pointer syntax"}

iex> ExJSONPointer.resolve(%{"a" => %{"b" => %{"c" => [1, 2, 3]}}}, "##/a")
{:error, "invalid JSON pointer syntax"}

iex> ExJSONPointer.resolve(%{"a" => %{"b" => %{"c" => [1, 2, 3]}}}, "#a")
{:error, "invalid JSON pointer syntax"}
```

### Scalar roots

`resolve/2`, `resolve_compiled/2`, `batch_resolve/2`, and `batch_resolve_reduce/4` accept any decoded JSON value, including strings, numbers, booleans, and JSON null (`nil`). Only `""` and `"#"` select the root. A scalar has no children, so a valid pointer with one or more tokens returns `{:error, "not found"}`.

```elixir
iex> ExJSONPointer.resolve(false, "#")
{:ok, false}

iex> ExJSONPointer.resolve(nil, "")
{:ok, nil}

iex> ExJSONPointer.resolve(false, "#/")
{:error, "not found"}

iex> ExJSONPointer.resolve(%{"" => false}, "#/")
{:ok, false}

iex> ExJSONPointer.resolve(false, "#bad")
{:error, "invalid JSON pointer syntax"}
```

## Compiled pointers

When the same pointer is applied repeatedly, compile it once to avoid repeated
splitting, URI decoding, and token-list allocation:

```elixir
iex> {:ok, pointer} = ExJSONPointer.compile("#/users/0/name")
iex> ExJSONPointer.resolve_compiled(%{"users" => [%{"name" => "alice"}]}, pointer)
{:ok, "alice"}
iex> ExJSONPointer.resolve_compiled(%{"users" => [%{"name" => "bob"}]}, pointer)
{:ok, "bob"}
```

For one-off lookups, `resolve/2` remains the simpler choice. Compiled pointers preserve the JSON-string and URI-fragment behavior of `resolve/2`.

## Path encode/decode helpers

Use `decode_path/1` to convert a JSON Pointer string (JSON string or URI fragment representation, including `#%2F` / `#%2f`) into a list of decoded string tokens, and `encode_path/2` to encode tokens back into a pointer string (`format: "json_string" | "uri_fragment"`, defaulting to `[format: "json_string"]`):

```elixir
iex> ExJSONPointer.decode_path("#/$defs/name")
{:ok, ["$defs", "name"]}

iex> ExJSONPointer.decode_path("#%2F$defs/name")
{:ok, ["$defs", "name"]}

iex> ExJSONPointer.decode_path("/items/0")
{:ok, ["items", "0"]}

iex> ExJSONPointer.decode_path("#")
{:ok, []}

iex> ExJSONPointer.encode_path(["a/b", "c~d", 0])
"/a~1b/c~0d/0"

iex> ExJSONPointer.encode_path(["$defs", "name"], format: "uri_fragment")
"#/$defs/name"

iex> ExJSONPointer.encode_path(["a b", "c%d", "x#"], format: "uri_fragment")
"#/a%20b/c%25d/x%23"

iex> ExJSONPointer.encode_path([], format: "uri_fragment")
"#"
```

## Traversal with an accumulator

`resolve_while/4` accepts either a JSON Pointer string or a decoded path of string tokens, so a path from `decode_path/1` can be reused directly:

```elixir
iex> document = %{"a/b" => %{"~1" => 42}}
iex> {:ok, path} = ExJSONPointer.decode_path("#/a~1b/~01")
iex> callback = fn value, _token, {_parent, count} ->
...>   {:cont, {value, count + 1}}
...> end
iex> ExJSONPointer.resolve_while(document, path, 0, callback)
{42, 2}
```

Decoded tokens are used literally and passed unchanged to the callback without re-decoding or unescaping. Numeric-looking map keys remain strings; indices are interpreted only when traversing arrays. The root paths `[]`, `""`, and `"#"` return `{document, acc}` without invoking the callback.

The callback can continue with `{:cont, {value, acc}}` or stop immediately with `{:halt, result}`. Missing targets return `{:error, "not found"}`.

## Batch Resolve

Use `batch_resolve/2` when resolving multiple JSON pointers against the same document. When pointers share common prefixes, traversal work is reused internally; for sparse pointer sets, it falls back to individual resolution:

```elixir
iex> doc = %{
...>   "users" => %{
...>     "1" => %{
...>       "profile" => %{"name" => "alice", "email" => "alice@example.com"},
...>       "settings" => %{"theme" => "dark"}
...>     }
...>   }
...> }
iex> ExJSONPointer.batch_resolve(doc, ["/users/1/profile/name", "/users/1/profile/email", "/users/1/settings/theme"])
%{
  "/users/1/profile/name" => {:ok, "alice"},
  "/users/1/profile/email" => {:ok, "alice@example.com"},
  "/users/1/settings/theme" => {:ok, "dark"}
}
```

Errors are reported per pointer in the returned map:

```elixir
iex> ExJSONPointer.batch_resolve(%{"foo" => "bar"}, ["", "#", "foo", "/missing"])
%{
  "" => {:ok, %{"foo" => "bar"}},
  "#" => {:ok, %{"foo" => "bar"}},
  "foo" => {:error, "invalid JSON pointer syntax"},
  "/missing" => {:error, "not found"}
}
```

When you want to aggregate or filter results directly into a custom accumulator without materializing the full `%{pointer => result}` map, use `batch_resolve_reduce/4`:

```elixir
iex> doc = %{
...>   "users" => %{
...>     "1" => %{
...>       "profile" => %{"name" => "alice", "email" => "alice@example.com"}
...>     }
...>   }
...> }
iex> ExJSONPointer.batch_resolve_reduce(
...>   doc,
...>   ["/users/1/profile/name", "/users/1/profile/email", "/users/2/profile/name"],
...>   %{},
...>   fn pointer, result, acc ->
...>     case result do
...>       {:ok, value} -> Map.put(acc, pointer, value)
...>       {:error, _reason} -> acc
...>     end
...>   end
...> )
%{
  "/users/1/profile/name" => "alice",
  "/users/1/profile/email" => "alice@example.com"
}
```

## Relative JSON Pointer

This library also supports [Relative JSON Pointer](https://datatracker.ietf.org/doc/html/draft-hha-relative-json-pointer-00), allowing references relative to a specific starting location within a JSON document.

A relative JSON pointer consists of:
- A non-negative integer (prefix) indicating how many levels up to traverse
- An optional index manipulation (`+N` or `-N`) for array elements
- An optional JSON pointer to navigate downward from the referenced location, or `#` to retrieve the key or array index of the referenced value

```elixir
iex> data = %{"foo" => ["bar", "baz"], "highly" => %{"nested" => %{"objects" => true}}}
iex> ExJSONPointer.resolve(data, "/foo/1", "0") # current value (0 levels up)
{:ok, "baz"}
iex> ExJSONPointer.resolve(data, "/foo/1", "1/0") # parent array, index 0
{:ok, "bar"}
iex> ExJSONPointer.resolve(data, "/foo/1", "0-1") # previous element in array
{:ok, "bar"}
iex> ExJSONPointer.resolve(data, "/foo/1", "2/highly/nested/objects") # root, then downward
{:ok, true}
iex> ExJSONPointer.resolve(data, "/foo/1", "0#") # index of current array element
{:ok, 1}

iex> data2 = %{"features" => [%{"name" => "environment friendly", "url" => "http://example.com"}]}
iex> ExJSONPointer.resolve(data2, "/features/0/url", "1/name")
{:ok, "environment friendly"}
iex> ExJSONPointer.resolve(data2, "/features/0/url", "2#") # key name of ancestor property
{:ok, "features"}
```

Line feeds in the slash-prefixed part of a relative pointer are part of the key.
A final line feed is no longer ignored: `"0/a\n"` selects `"a\n"`, not `"a"`.
A line break after a bare number, an index adjustment, or the `#` operator is invalid.

```elixir
iex> doc = %{"root" => %{"a" => 1, "a\n" => 2}}
iex> ExJSONPointer.resolve(doc, "/root", "0/a\n")
{:ok, 2}

iex> ExJSONPointer.valid_relative_json_pointer?("0#\n")
false
```

## Validation

Use `valid_json_pointer?/1` (RFC 6901 §5 JSON string representation) and `valid_relative_json_pointer?/1` to validate pointer syntax:

```elixir
iex> ExJSONPointer.valid_json_pointer?("/foo/bar~0/baz~1")
true

iex> ExJSONPointer.valid_json_pointer?("#/foo")
false

iex> ExJSONPointer.valid_relative_json_pointer?("0#")
true

iex> ExJSONPointer.valid_relative_json_pointer?("0##")
false
```

Please see the test cases for more examples.
