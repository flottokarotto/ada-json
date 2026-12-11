# Ada_JSON

A standalone Ada 2012 JSON library (`Ada_JSON`) modeled after the `GNATCOLL.JSON` API, with first-class 64-bit signed integer (`Int_64` / `Interfaces.Integer_64`) support and an RFC 8259-compliant parser and serializer.

## Features

- **`GNATCOLL.JSON`-style API**: `JSON_Value` (reference-counted controlled handle), `JSON_Array`, `JSON_Null`, `Empty_Array`, `Create`, `Create_Object`, `Get`, `Set_Field`, `Set_Field_Long_Float`, `Set_Field_If_Not_Empty`, `Has_Field`, `Unset_Field`, `Clear`, `Clone`, `Length`, `Is_Empty`, `Append`, `Prepend`, `Set_Element`, `Sort`, `Sort_Fields`, `Map_JSON_Object`, `Gen_Map_JSON_Object`, `Read`, `Read_File`, `Write`.
- **Full `Int_64` support**:
  - `subtype Int_64 is Interfaces.Integer_64;`
  - Exact storage, parsing (`-9223372036854775808` .. `9223372036854775807`), and serialization without double-precision rounding.
  - Dedicated `Create (Int_64)`, `Get (JSON_Value) return Int_64`, `Get_Int_64`, `Get (JSON_Value, Field) return Int_64`, and `Set_Field (JSON_Value, Field_Name, Int_64)`.
  - Numbers outside `Int_64'Range` fall back cleanly to `JSON_Float_Type` (`Long_Float`).
- **RFC 8259 & UTF-8 compliance**:
  - Strict whitespace, number, and string validation with 1-based `Line` / `Column` error reporting (`Read_Result` / `Parsing_Error` / `Format_Parsing_Error` or `Invalid_JSON_Stream`).
  - Optional UTF-8 BOM handling, RFC 3629 UTF-8 sequence validation, `\uXXXX` BMP escapes, and UTF-16 surrogate pair decoding to UTF-8.
  - Compact (`Compact => True`) and 2-space pretty-printed (`Compact => False`) output; invalid floats (`NaN`, `Inf`) raise `Constraint_Error`.
- **O(1) object field lookup**: Object fields preserve insertion order while supporting hash-indexed field lookups and updates.
- **String utility helpers (`Ada_JSON.Utility`)**: `Escape_String`, `Escape_Non_ASCII_String`, and `Un_Escape_String` (`GNATCOLL.JSON.Utility`-compatible).

## Building & Testing

### GPRbuild Profiles

`ada_json.gpr` supports two scenario variables:

- `ADA_JSON_BUILD_MODE`: `release` (default), `debug`, or `validation` (`-gnatwe` treats warnings as errors)
- `ADA_JSON_LIBRARY_TYPE`: `static` (default), `static-pic`, or `relocatable`

```bash
# Build library (default: release, static)
gprbuild -p -P ada_json.gpr

# Build relocatable shared library
gprbuild -p -P ada_json.gpr -XADA_JSON_BUILD_MODE=release -XADA_JSON_LIBRARY_TYPE=relocatable

# Build & run tests (validation mode)
gprbuild -p -P tests/ada_json_tests.gpr -XADA_JSON_BUILD_MODE=validation
./bin/test_ada_json

# Memory-leak check with Valgrind (debug mode)
gprbuild -p -P tests/ada_json_tests.gpr -XADA_JSON_BUILD_MODE=debug
valgrind --leak-check=full --error-exitcode=1 ./bin/test_ada_json
```

### Alire

An `alire.toml` manifest is included (`alr show`, `alr build`), with GPR externals `ADA_JSON_BUILD_MODE` and `ADA_JSON_LIBRARY_TYPE`.

## Semantics & Limitations

- **Reference semantics & concurrency**: `JSON_Value` uses non-atomic reference counting; assigning a `JSON_Value` shares the underlying node (use `Clone` for a deep copy). Do not share mutable `JSON_Value` handles concurrently across Ada tasks without external synchronization.
- **Cycle prevention**: Attempting to insert a container into itself or a descendant (via `Set_Field` or `Append`) raises `Circular_Reference` before mutating the container.
- **UTF-8 validation**: String constructors (`Create`), field names (`Set_Field`), `Write`, `Ada_JSON.Utility.Escape_String` / `Escape_Non_ASCII_String`, and the parser enforce valid RFC 3629 UTF-8 and raise `Invalid_JSON_Stream` (or return a `Parsing_Error`) on invalid byte sequences.
- **Nesting depth**: The parser enforces a maximum nesting depth of 512 levels.

## Usage Example

> **Note on integer literals:** Because `Create` and `Set_Field` are overloaded for `Integer`, `Long_Long_Integer`, and `Int_64`, bare integer literals (like `42`) should be qualified in Ada (e.g. `Int_64'(42)` or `Integer'(42)`). Similarly, when nesting `Read (Write (...))`, qualify `UTF8_String'(Write (...))` to disambiguate between `String` and `Unbounded_String`.

```ada
with Ada.Text_IO;
with Ada_JSON; use Ada_JSON;

procedure Example is
   Obj : constant JSON_Value := Create_Object;
   Arr : JSON_Array := Empty_Array;
   Res : Read_Result;
begin
   Obj.Set_Field ("id", Int_64'(9_223_372_036_854_775_807));
   Obj.Set_Field ("name", UTF8_String'("Ada"));
   Append (Arr, Create (Int_64'(-9_223_372_036_854_775_808)));
   Obj.Set_Field ("limits", Arr);

   Ada.Text_IO.Put_Line (UTF8_String'(Write (Obj, Compact => False)));

   Res := Read (UTF8_String'(Write (Obj)));
   if Res.Success then
      Ada.Text_IO.Put_Line
        ("ID =" & Int_64'Image (Res.Value.Get ("id").Get_Int_64));
   else
      Ada.Text_IO.Put_Line (Format_Parsing_Error (Res.Error));
   end if;
end Example;
```

## License

This project is licensed under the Zero-Clause BSD (`0BSD`) license. See [LICENSE](LICENSE) for details.
