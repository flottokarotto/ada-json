--  SPDX-License-Identifier: 0BSD

private package Ada_JSON.Internal is

   function Make_Field
     (Key : UTF8_String;
      Val : JSON_Value) return Object_Field;
   pragma Inline (Make_Field);

   function Field_Key_Equals
     (F   : Object_Field;
      Key : UTF8_String) return Boolean;
   pragma Inline (Field_Key_Equals);

   function Field_Key_String (F : Object_Field) return UTF8_String;
   pragma Inline (Field_Key_String);

   function Field_Key_Less (Left, Right : Object_Field) return Boolean;
   pragma Inline (Field_Key_Less);

   function String_Slice (Data : JSON_Value_Access) return UTF8_String;
   pragma Inline (String_Slice);

   function String_Unbounded
     (Data : JSON_Value_Access) return UTF8_Unbounded_String;
   pragma Inline (String_Unbounded);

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
