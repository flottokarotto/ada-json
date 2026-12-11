--  SPDX-License-Identifier: 0BSD

package body Ada_JSON.Internal is

   use Ada.Strings.Unbounded;

   Index_Threshold : constant := 16;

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
            if Data.Obj_Value.Constant_Reference (I).Key = Key then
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
   begin
      return Create_Trusted_String (To_Unbounded_String (Val));
   end Create_Trusted_String;

   function Create_Trusted_String
     (Val : UTF8_Unbounded_String) return JSON_Value is
   begin
      return
        (Ada.Finalization.Controlled with
         Data => new JSON_Value_Record'
           (Kind      => JSON_String_Type,
            Ref_Count => 1,
            Str_Value => Val));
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
      Entry_Item : constant Object_Field :=
        (Key => To_Unbounded_String (Field_Name),
         Val => Field);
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
                    (To_String (Val.Data.Obj_Value.Constant_Reference (I).Key),
                     I);
               end loop;
            end if;
         end;
      else
         Val.Data.Obj_Value.Replace_Element (Idx, Entry_Item);
      end if;
   end Set_Field_Trusted;

end Ada_JSON.Internal;
