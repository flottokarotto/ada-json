--  SPDX-License-Identifier: 0BSD

package body Ada_JSON.Internal is

   use Ada.Strings.Unbounded;

   Index_Threshold : constant := 16;

   ----------------
   -- Make_Field --
   ----------------

   function Make_Field
     (Key : UTF8_String;
      Val : JSON_Value) return Object_Field
   is
      Res : Object_Field :=
        (Key_Len    => Key'Length,
         Key_Inline => (others => ' '),
         Key_Long   => Null_Unbounded_String,
         Val        => Val);
   begin
      if Key'Length <= Key_Inline_Max then
         if Key'Length > 0 then
            Res.Key_Inline (1 .. Key'Length) := Key;
         end if;
      else
         Res.Key_Long := To_Unbounded_String (Key);
      end if;
      return Res;
   end Make_Field;

   ----------------------
   -- Field_Key_Equals --
   ----------------------

   function Field_Key_Equals
     (F   : Object_Field;
      Key : UTF8_String) return Boolean is
   begin
      if F.Key_Len /= Key'Length then
         return False;
      elsif F.Key_Len <= Key_Inline_Max then
         return F.Key_Inline (1 .. F.Key_Len) = Key;
      else
         return F.Key_Long = Key;
      end if;
   end Field_Key_Equals;

   ----------------------
   -- Field_Key_String --
   ----------------------

   function Field_Key_String (F : Object_Field) return UTF8_String is
   begin
      if F.Key_Len <= Key_Inline_Max then
         return F.Key_Inline (1 .. F.Key_Len);
      else
         return To_String (F.Key_Long);
      end if;
   end Field_Key_String;

   --------------------
   -- Field_Key_Less --
   --------------------

   function Field_Key_Less (Left, Right : Object_Field) return Boolean is
   begin
      return Field_Key_String (Left) < Field_Key_String (Right);
   end Field_Key_Less;

   ------------------
   -- String_Slice --
   ------------------

   function String_Slice (Data : JSON_Value_Access) return UTF8_String is
   begin
      if Data.Str_Len <= Str_Inline_Max then
         return Data.Str_Inline (1 .. Data.Str_Len);
      else
         return To_String (Data.Str_Long);
      end if;
   end String_Slice;

   ----------------------
   -- String_Unbounded --
   ----------------------

   function String_Unbounded
     (Data : JSON_Value_Access) return UTF8_Unbounded_String is
   begin
      if Data.Str_Len <= Str_Inline_Max then
         return To_Unbounded_String (Data.Str_Inline (1 .. Data.Str_Len));
      else
         return Data.Str_Long;
      end if;
   end String_Unbounded;

   ----------------------
   -- Find_Field_Index --
   ----------------------

   function Find_Field_Index
     (Data : JSON_Value_Access;
      Key  : UTF8_String) return Natural is
   begin
      if not Data.Obj_Index.Is_Empty then
         declare
            Cur : constant Field_Index_Maps.Cursor := Data.Obj_Index.Find (Key);
         begin
            if Field_Index_Maps.Has_Element (Cur) then
               return Field_Index_Maps.Element (Cur);
            end if;
            return 0;
         end;
      else
         for I in 1 .. Natural (Data.Obj_Value.Length) loop
            if Field_Key_Equals (Data.Obj_Value.Constant_Reference (I), Key)
            then
               return I;
            end if;
         end loop;
         return 0;
      end if;
   end Find_Field_Index;

   ---------------------------
   -- Create_Trusted_String --
   ---------------------------

   function Create_Trusted_String (Val : UTF8_String) return JSON_Value is
      Rec : constant JSON_Value_Access :=
        new JSON_Value_Record (Kind => JSON_String_Type);
   begin
      Rec.Ref_Count := 1;
      Rec.Str_Len := Val'Length;
      if Val'Length <= Str_Inline_Max then
         if Val'Length > 0 then
            Rec.Str_Inline (1 .. Val'Length) := Val;
         end if;
      else
         Rec.Str_Long := To_Unbounded_String (Val);
      end if;
      return (Ada.Finalization.Controlled with Data => Rec);
   end Create_Trusted_String;

   function Create_Trusted_String
     (Val : UTF8_Unbounded_String) return JSON_Value
   is
      Len : constant Natural := Length (Val);
      Rec : constant JSON_Value_Access :=
        new JSON_Value_Record (Kind => JSON_String_Type);
   begin
      Rec.Ref_Count := 1;
      Rec.Str_Len := Len;
      if Len <= Str_Inline_Max then
         if Len > 0 then
            Rec.Str_Inline (1 .. Len) := To_String (Val);
         end if;
      else
         Rec.Str_Long := Val;
      end if;
      return (Ada.Finalization.Controlled with Data => Rec);
   end Create_Trusted_String;

   -----------------------
   -- Set_Field_Trusted --
   -----------------------

   procedure Set_Field_Trusted
     (Val        : JSON_Value;
      Field_Name : UTF8_String;
      Field      : JSON_Value)
   is
      Idx        : constant Natural :=
        Find_Field_Index (Val.Data, Field_Name);
      Entry_Item : constant Object_Field := Make_Field (Field_Name, Field);
   begin
      if Idx = 0 then
         Val.Data.Obj_Value.Append (Entry_Item);
         declare
            New_Idx : constant Positive :=
              Natural (Val.Data.Obj_Value.Length);
         begin
            if not Val.Data.Obj_Index.Is_Empty then
               Val.Data.Obj_Index.Insert (Field_Name, New_Idx);
            elsif New_Idx > Index_Threshold then
               Val.Data.Obj_Index.Reserve_Capacity (64);
               for I in 1 .. New_Idx loop
                  Val.Data.Obj_Index.Insert
                    (Field_Key_String (Val.Data.Obj_Value.Constant_Reference (I)),
                     I);
               end loop;
            end if;
         end;
      else
         Val.Data.Obj_Value.Replace_Element (Idx, Entry_Item);
      end if;
   end Set_Field_Trusted;

end Ada_JSON.Internal;
