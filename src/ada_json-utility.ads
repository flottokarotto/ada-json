--  SPDX-License-Identifier: 0BSD

package Ada_JSON.Utility is
--  Low-level JSON string escaping and unescaping helpers modeled after
--  GNATCOLL.JSON.Utility.

   function Escape_String (Text : UTF8_String) return UTF8_Unbounded_String;
   --  Encode Text as a double-quoted JSON string literal, preserving valid
   --  non-ASCII UTF-8 bytes.

   function Escape_String (Text : UTF8_String) return UTF8_String;
   --  String-returning overload of Escape_String.

   function Escape_Non_ASCII_String
     (Text : UTF8_String) return UTF8_Unbounded_String;
   --  Encode Text as a double-quoted JSON string literal, escaping all
   --  non-ASCII UTF-8 code points as \uXXXX (or UTF-16 surrogate pairs).
   --  Raises Invalid_JSON_Stream if Text contains invalid UTF-8 sequences.

   function Escape_Non_ASCII_String (Text : UTF8_String) return UTF8_String;
   --  String-returning overload of Escape_Non_ASCII_String.

   function Un_Escape_String (Text : UTF8_String) return UTF8_Unbounded_String;
   --  Decode a double-quoted JSON string literal (including \uXXXX and UTF-16
   --  surrogate pairs) into UTF-8. Raises Invalid_JSON_Stream on invalid input.

   function Un_Escape_String (Text : UTF8_String) return UTF8_String;
   --  String-returning overload of Un_Escape_String.

   function Un_Escape_String
     (Text : UTF8_String;
      Low  : Positive;
      High : Natural) return UTF8_Unbounded_String;
   --  Decode the slice Text (Low .. High) as a double-quoted JSON string
   --  literal. Raises Invalid_JSON_Stream on invalid bounds or malformed input.

end Ada_JSON.Utility;
