--  SPDX-License-Identifier: 0BSD

private package Ada_JSON.Internal is

   function Find_Field_Index
     (Data : JSON_Value_Access;
      Key  : UTF8_String) return Natural;

   function Create_Trusted_String (Val : UTF8_String) return JSON_Value;
   function Create_Trusted_String
     (Val : UTF8_Unbounded_String) return JSON_Value;

   procedure Set_Field_Trusted
     (Val        : JSON_Value;
      Field_Name : UTF8_String;
      Field      : JSON_Value);

end Ada_JSON.Internal;
