# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [0.1.1] - 2026-12-11

### Changed
- Zero-allocation object field lookups using `Ada.Containers.Indefinite_Hashed_Maps` (`UTF8_String` keys) and a lazy hash index (`Index_Threshold := 16`) for small objects.
- Slice/chunk-based string parsing (`Parse_String_Token`) and escaping (`Append_Escaped_String`), plus in-place array construction in `Parse_Array`.
- By-reference container iteration (`Constant_Reference`) in equality, cloning, typed object `Get`, and serialization.

## [0.1.0] - 2026-12-11

### Added
- `Ada_JSON` package with `GNATCOLL.JSON`-compatible API (`JSON_Value`, `JSON_Array`, `JSON_Null`, `Empty_Array`, `Create`, `Create_Object`, `Get`, `Set_Field`, `Set_Field_Long_Float`, `Set_Field_If_Not_Empty`, `Has_Field`, `Unset_Field`, `Clear`, `Clone`, `"="`, `Append`, `Prepend`, `Set_Element`, `Sort`, `Sort_Fields`, `Map_JSON_Object`, `Gen_Map_JSON_Object`, `Read`, `Read_File`, `Write`).
- First-class 64-bit signed integer support (`Int_64` backed by `Interfaces.Integer_64`), including exact parsing/serialization across `Int_64'First .. Int_64'Last` and `Long_Float` fallback for integers outside `Int_64'Range`.
- Strict RFC 8259 parser with 1-based line/column diagnostics, UTF-8 BOM handling, RFC 3629 UTF-8 validation, `\uXXXX` and UTF-16 surrogate pair decoding, and nesting depth limit (512).
- Compact and 2-space pretty-printed JSON serializer with NaN/Inf rejection.
- O(1) object field lookup backed by `Ada.Containers.Hashed_Maps` while preserving insertion order.
- Configurable GPR build profiles (`release`, `debug`, `validation`) and library kinds (`static`, `static-pic`, `relocatable`), `alire.toml` manifest, GitHub Actions CI workflow, and comprehensive test suite.
- Zero-Clause BSD (`0BSD`) license.
