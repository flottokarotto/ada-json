--  SPDX-License-Identifier: 0BSD

with Ada.Strings;
with Ada.Strings.Fixed;

package body Ada_JSON.Serializer is

   use Ada.Strings.Unbounded;

   Hex_Digits : constant String := "0123456789ABCDEF";

   procedure Append_Escaped_String
     (Buf : in out Unbounded_String;
      Str : UTF8_String);

   function Format_Float (Val : Long_Float) return String;

   procedure Append_Indent
     (Buf   : in out Unbounded_String;
      Depth : Natural);

   procedure Append_Value
     (Buf     : in out Unbounded_String;
      Item    : JSON_Value;
      Compact : Boolean;
      Depth   : Natural);

   ---------------------------
   -- Append_Escaped_String --
   ---------------------------

   procedure Append_Escaped_String
     (Buf : in out Unbounded_String;
      Str : UTF8_String)
   is
      Code : Natural;
   begin
      Append (Buf, '"');
      for C of Str loop
         case C is
            when '"' =>
               Append (Buf, "\""");
            when '\' =>
               Append (Buf, "\\");
            when ASCII.BS =>
               Append (Buf, "\b");
            when ASCII.FF =>
               Append (Buf, "\f");
            when ASCII.LF =>
               Append (Buf, "\n");
            when ASCII.CR =>
               Append (Buf, "\r");
            when ASCII.HT =>
               Append (Buf, "\t");
            when others =>
               Code := Character'Pos (C);
               if Code < 16#20# then
                  Append (Buf, "\u00");
                  Append (Buf, Hex_Digits (Code / 16 + 1));
                  Append (Buf, Hex_Digits (Code mod 16 + 1));
               else
                  Append (Buf, C);
               end if;
         end case;
      end loop;
      Append (Buf, '"');
   end Append_Escaped_String;

   ------------------
   -- Format_Float --
   ------------------

   function Format_Float (Val : Long_Float) return String is
   begin
      if not Val'Valid then
         raise Constraint_Error with "Cannot serialize invalid Long_Float";
      end if;

      declare
         Img      : constant String :=
           Ada.Strings.Fixed.Trim (Long_Float'Image (Val), Ada.Strings.Left);
         E_Pos    : Natural := 0;
         Dot_Pos  : Natural := 0;
         Mant_End : Natural;
         Zero_Exp : Boolean := True;
      begin
         for I in Img'Range loop
            if Img (I) = 'E' or else Img (I) = 'e' then
               E_Pos := I;
               exit;
            elsif Img (I) = '.' then
               Dot_Pos := I;
            end if;
         end loop;

         if E_Pos = 0 then
            Mant_End := Img'Last;
         else
            Mant_End := E_Pos - 1;
         end if;

         if Dot_Pos /= 0 then
            while Mant_End > Dot_Pos + 1 and then Img (Mant_End) = '0' loop
               Mant_End := Mant_End - 1;
            end loop;
         end if;

         if E_Pos = 0 then
            return Img (Img'First .. Mant_End);
         end if;

         for I in E_Pos + 1 .. Img'Last loop
            if Img (I) /= '+' and then Img (I) /= '-' and then Img (I) /= '0' then
               Zero_Exp := False;
               exit;
            end if;
         end loop;

         if Zero_Exp then
            return Img (Img'First .. Mant_End);
         else
            return Img (Img'First .. Mant_End) & Img (E_Pos .. Img'Last);
         end if;
      end;
   end Format_Float;

   -------------------
   -- Append_Indent --
   -------------------

   procedure Append_Indent
     (Buf   : in out Unbounded_String;
      Depth : Natural) is
   begin
      for I in 1 .. Depth loop
         pragma Unreferenced (I);
         Append (Buf, "  ");
      end loop;
   end Append_Indent;

   ------------------
   -- Append_Value --
   ------------------

   procedure Append_Value
     (Buf     : in out Unbounded_String;
      Item    : JSON_Value;
      Compact : Boolean;
      Depth   : Natural) is
   begin
      case Item.Kind is
         when JSON_Null_Type =>
            Append (Buf, "null");

         when JSON_Boolean_Type =>
            if Item.Data.Bool_Value then
               Append (Buf, "true");
            else
               Append (Buf, "false");
            end if;

         when JSON_Int_Type =>
            Append
              (Buf,
               Ada.Strings.Fixed.Trim
                 (Int_64'Image (Item.Data.Int_Value), Ada.Strings.Left));

         when JSON_Float_Type =>
            Append (Buf, Format_Float (Item.Data.Flt_Value));

         when JSON_String_Type =>
            Append_Escaped_String (Buf, To_String (Item.Data.Str_Value));

         when JSON_Array_Type =>
            declare
               Len : constant Natural := Length (Item.Data.Arr_Value);
            begin
               if Len = 0 then
                  Append (Buf, "[]");
                  return;
               end if;

               Append (Buf, '[');
               for I in 1 .. Len loop
                  if I > 1 then
                     Append (Buf, ',');
                  end if;
                  if not Compact then
                     Append (Buf, ASCII.LF);
                     Append_Indent (Buf, Depth + 1);
                  end if;
                  Append_Value
                    (Buf     => Buf,
                     Item    => Get (Item.Data.Arr_Value, I),
                     Compact => Compact,
                     Depth   => Depth + 1);
               end loop;
               if not Compact then
                  Append (Buf, ASCII.LF);
                  Append_Indent (Buf, Depth);
               end if;
               Append (Buf, ']');
            end;

         when JSON_Object_Type =>
            declare
               Len : constant Natural := Natural (Item.Data.Obj_Value.Length);
            begin
               if Len = 0 then
                  Append (Buf, "{}");
                  return;
               end if;

               Append (Buf, '{');
               for I in 1 .. Len loop
                  declare
                     F : constant Object_Field :=
                       Item.Data.Obj_Value.Element (I);
                  begin
                     if I > 1 then
                        Append (Buf, ',');
                     end if;
                     if not Compact then
                        Append (Buf, ASCII.LF);
                        Append_Indent (Buf, Depth + 1);
                     end if;
                     Append_Escaped_String (Buf, To_String (F.Key));
                     if Compact then
                        Append (Buf, ':');
                     else
                        Append (Buf, ": ");
                     end if;
                     Append_Value
                       (Buf     => Buf,
                        Item    => F.Val,
                        Compact => Compact,
                        Depth   => Depth + 1);
                  end;
               end loop;
               if not Compact then
                  Append (Buf, ASCII.LF);
                  Append_Indent (Buf, Depth);
               end if;
               Append (Buf, '}');
            end;
      end case;
   end Append_Value;

   ---------------
   -- Serialize --
   ---------------

   function Serialize
     (Item    : JSON_Value;
      Compact : Boolean := True) return UTF8_Unbounded_String
   is
      Buf : Unbounded_String;
   begin
      Append_Value
        (Buf     => Buf,
         Item    => Item,
         Compact => Compact,
         Depth   => 0);
      return Buf;
   end Serialize;

end Ada_JSON.Serializer;
