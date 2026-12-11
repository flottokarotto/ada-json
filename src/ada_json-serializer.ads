--  SPDX-License-Identifier: 0BSD

private package Ada_JSON.Serializer is

   function Serialize
     (Item    : JSON_Value;
      Compact : Boolean := True) return UTF8_Unbounded_String;

end Ada_JSON.Serializer;
