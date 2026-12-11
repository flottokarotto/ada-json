# Ada_JSON

A standalone Ada 2012 JSON library (`Ada_JSON`) modeled after the `GNATCOLL.JSON` API, with first-class 64-bit signed integer (`Int_64` / `Interfaces.Integer_64`) support and an RFC 8259-compliant parser and serializer.

## Features

- **`GNATCOLL.JSON`-style API**: `JSON_Value` (reference-counted controlled handle), `JSON_Array`, `JSON_Null`, `Empty_Array`, `Create`, `Create_Object`, `Get`, `Set_Field`, `Set_Field_Long_Float`, `Set_Field_If_Not_Empty`, `Has_Field`, `Unset_Field`, `Clear`, `Clone`, `Length`, `Is_Empty`, `Append`, `Prepend`, `Set_Element`, `Sort`, `Sort_Fields`, `Map_JSON_Object`, `Gen_Map_JSON_Object`, `Read`, `Read_File`, `Write`.
- **Full `Int_64` support**:
  - `subtype Int_64 is Interfaces.Integer_64;`
  - Exact storage, parsing (`-9223372036854775808` .. `9223372036854775807`), and serialization without double-precision rounding.
  - Dedicated `Create (Int_64)`, `Get (JSON_Value) return Int_64`, `Get_Int_64`, `Get (JSON_Value, Field) return Int_64`, and `Set_Field (JSON_Value, Field_Name, Int_64)`.
  - Numbers outside `Int_64'Range` fall back cleanly to `JSON_Float_Type` (`Long_Float`).
- **RFC 8259 Parser & Serializer**:
  - Strict whitespace, number, and string validation with 1-based `Line` / `Column` error reporting (`Read_Result` / `Parsing_Error` / `Format_Parsing_Error` or `Invalid_JSON_Stream`).
  - UTF-8 BOM handling, `\uXXXX` BMP escapes, and UTF-16 surrogate pair decoding to UTF-8.
  - Compact (`Compact => True`) and 2-space pretty-printed (`Compact => False`) output.

## Building & Testing

```bash
gprbuild -p -P ada_json.gpr
gprbuild -p -P tests/ada_json_tests.gpr
./bin/test_ada_json
```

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
