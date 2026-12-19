--  SPDX-License-Identifier: 0BSD

with Ada.Strings;
with Ada.Strings.Fixed;
with Ada.Unchecked_Deallocation;

package body Ada_JSON.Serializer is

   use Ada.Strings.Unbounded;
   use type Interfaces.Unsigned_64;

   Hex_Digits : constant String := "0123456789ABCDEF";
   Stack_Cap  : constant := 1024;

   type String_Access is access String;

   procedure Free_String is new Ada.Unchecked_Deallocation
     (Object => String,
      Name   => String_Access);

   package Buffers is
      type Out_Buffer is new Ada.Finalization.Limited_Controlled with record
         Len   : Natural := 0;
         Stack : String (1 .. Stack_Cap) := (others => ' ');
         Heap  : String_Access := null;
      end record;

      overriding procedure Finalize (B : in out Out_Buffer);
   end Buffers;

   package body Buffers is
      overriding procedure Finalize (B : in out Out_Buffer) is
         Ptr : String_Access := B.Heap;
      begin
         B.Heap := null;
         if Ptr /= null then
            Free_String (Ptr);
         end if;
      end Finalize;
   end Buffers;

   subtype Out_Buffer is Buffers.Out_Buffer;

   procedure Grow (B : in out Out_Buffer; Needed : Natural);
   procedure Put_Char (B : in out Out_Buffer; C : Character);
   pragma Inline (Put_Char);

   procedure Put_Str (B : in out Out_Buffer; S : String);
   pragma Inline (Put_Str);

   procedure Put_Int64 (B : in out Out_Buffer; Val : Int_64);

   procedure Put_Escaped_String (B : in out Out_Buffer; Str : UTF8_String);
   function Format_Float (Val : Long_Float) return String;
   procedure Put_Indent (B : in out Out_Buffer; Depth : Natural);

   procedure Put_Value
     (B       : in out Out_Buffer;
      Item    : JSON_Value;
      Compact : Boolean;
      Depth   : Natural);

   ----------
   -- Grow --
   ----------

   procedure Grow (B : in out Out_Buffer; Needed : Natural) is
      Target_Len : constant Natural := B.Len + Needed;
      New_Cap    : Natural;
      New_Buf    : String_Access;
      Old_Buf    : String_Access;
   begin
      if B.Heap = null then
         New_Cap := Stack_Cap * 2;
         while New_Cap < Target_Len loop
            New_Cap := New_Cap * 2;
         end loop;
         New_Buf := new String (1 .. New_Cap);
         if B.Len > 0 then
            New_Buf (1 .. B.Len) := B.Stack (1 .. B.Len);
         end if;
         B.Heap := New_Buf;
      else
         New_Cap := B.Heap'Length * 2;
         while New_Cap < Target_Len loop
            New_Cap := New_Cap * 2;
         end loop;
         New_Buf := new String (1 .. New_Cap);
         if B.Len > 0 then
            New_Buf (1 .. B.Len) := B.Heap (1 .. B.Len);
         end if;
         Old_Buf := B.Heap;
         B.Heap := New_Buf;
         Free_String (Old_Buf);
      end if;
   end Grow;

   --------------
   -- Put_Char --
   --------------

   procedure Put_Char (B : in out Out_Buffer; C : Character) is
   begin
      if B.Heap = null then
         if B.Len + 1 > Stack_Cap then
            Grow (B, 1);
            B.Len := B.Len + 1;
            B.Heap (B.Len) := C;
         else
            B.Len := B.Len + 1;
            B.Stack (B.Len) := C;
         end if;
      else
         if B.Len + 1 > B.Heap'Length then
            Grow (B, 1);
         end if;
         B.Len := B.Len + 1;
         B.Heap (B.Len) := C;
      end if;
   end Put_Char;

   -------------
   -- Put_Str --
   -------------

   procedure Put_Str (B : in out Out_Buffer; S : String) is
      N : constant Natural := S'Length;
   begin
      if N = 0 then
         return;
      end if;
      if B.Heap = null then
         if B.Len + N > Stack_Cap then
            Grow (B, N);
            B.Heap (B.Len + 1 .. B.Len + N) := S;
            B.Len := B.Len + N;
         else
            B.Stack (B.Len + 1 .. B.Len + N) := S;
            B.Len := B.Len + N;
         end if;
      else
         if B.Len + N > B.Heap'Length then
            Grow (B, N);
         end if;
         B.Heap (B.Len + 1 .. B.Len + N) := S;
         B.Len := B.Len + N;
      end if;
   end Put_Str;

   ---------------
   -- Put_Int64 --
   ---------------

   procedure Put_Int64 (B : in out Out_Buffer; Val : Int_64) is
      use type Int_64;
      use Interfaces;
      Tmp : String (1 .. 21);
      Pos : Positive := Tmp'Last;
      Mag : Unsigned_64;
      Neg : constant Boolean := Val < 0;
   begin
      if Val = 0 then
         Put_Char (B, '0');
         return;
      end if;

      if Val = Int_64'First then
         Mag := Unsigned_64 (Int_64'Last) + 1;
      elsif Neg then
         Mag := Unsigned_64 (-Val);
      else
         Mag := Unsigned_64 (Val);
      end if;

      while Mag > 0 loop
         Tmp (Pos) := Character'Val (Character'Pos ('0') + Natural (Mag mod 10));
         Mag := Mag / 10;
         if Mag > 0 then
            Pos := Pos - 1;
         end if;
      end loop;

      if Neg then
         Pos := Pos - 1;
         Tmp (Pos) := '-';
      end if;

      Put_Str (B, Tmp (Pos .. Tmp'Last));
   end Put_Int64;

   ------------------------
   -- Put_Escaped_String --
   ------------------------

   procedure Put_Escaped_String (B : in out Out_Buffer; Str : UTF8_String) is
      Code        : Natural;
      Chunk_Start : Positive := Str'First;
      C           : Character;
   begin
      Put_Char (B, '"');
      for I in Str'Range loop
         C := Str (I);
         if C = '"' or else C = '\' or else Character'Pos (C) < 16#20# then
            if I > Chunk_Start then
               Put_Str (B, Str (Chunk_Start .. I - 1));
            end if;
            case C is
               when '"' =>
                  Put_Str (B, "\""");
               when '\' =>
                  Put_Str (B, "\\");
               when ASCII.BS =>
                  Put_Str (B, "\b");
               when ASCII.FF =>
                  Put_Str (B, "\f");
               when ASCII.LF =>
                  Put_Str (B, "\n");
               when ASCII.CR =>
                  Put_Str (B, "\r");
               when ASCII.HT =>
                  Put_Str (B, "\t");
               when others =>
                  Code := Character'Pos (C);
                  Put_Str (B, "\u00");
                  Put_Char (B, Hex_Digits (Code / 16 + 1));
                  Put_Char (B, Hex_Digits (Code mod 16 + 1));
            end case;
            Chunk_Start := I + 1;
         end if;
      end loop;
      if Chunk_Start <= Str'Last then
         Put_Str (B, Str (Chunk_Start .. Str'Last));
      end if;
      Put_Char (B, '"');
   end Put_Escaped_String;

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
            if Img (I) /= '+' and then Img (I) /= '-' and then Img (I) /= '0'
            then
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

   ----------------
   -- Put_Indent --
   ----------------

   procedure Put_Indent (B : in out Out_Buffer; Depth : Natural) is
   begin
      if Depth > 0 then
         Put_Str (B, (1 .. Depth * 2 => ' '));
      end if;
   end Put_Indent;

   ---------------
   -- Put_Value --
   ---------------

   procedure Put_Value
     (B       : in out Out_Buffer;
      Item    : JSON_Value;
      Compact : Boolean;
      Depth   : Natural) is
   begin
      case Item.Kind is
         when JSON_Null_Type =>
            Put_Str (B, "null");

         when JSON_Boolean_Type =>
            if Item.Data.Bool_Value then
               Put_Str (B, "true");
            else
               Put_Str (B, "false");
            end if;

         when JSON_Int_Type =>
            Put_Int64 (B, Item.Data.Int_Value);

         when JSON_Float_Type =>
            Put_Str (B, Format_Float (Item.Data.Flt_Value));

         when JSON_String_Type =>
            if Item.Data.Str_Len <= Str_Inline_Max then
               Put_Escaped_String
                 (B, Item.Data.Str_Inline (1 .. Item.Data.Str_Len));
            else
               Put_Escaped_String (B, To_String (Item.Data.Str_Long));
            end if;

         when JSON_Array_Type =>
            declare
               Len : constant Natural := Length (Item.Data.Arr_Value);
            begin
               if Len = 0 then
                  Put_Str (B, "[]");
                  return;
               end if;

               Put_Char (B, '[');
               for I in 1 .. Len loop
                  if I > 1 then
                     Put_Char (B, ',');
                  end if;
                  if not Compact then
                     Put_Char (B, ASCII.LF);
                     Put_Indent (B, Depth + 1);
                  end if;
                  Put_Value
                    (B       => B,
                     Item    => Item.Data.Arr_Value.Vals.Constant_Reference (I),
                     Compact => Compact,
                     Depth   => Depth + 1);
               end loop;
               if not Compact then
                  Put_Char (B, ASCII.LF);
                  Put_Indent (B, Depth);
               end if;
               Put_Char (B, ']');
            end;

         when JSON_Object_Type =>
            declare
               Len : constant Natural := Natural (Item.Data.Obj_Value.Length);
            begin
               if Len = 0 then
                  Put_Str (B, "{}");
                  return;
               end if;

               Put_Char (B, '{');
               for I in 1 .. Len loop
                  declare
                     F : Field_Vectors.Constant_Reference_Type renames
                       Item.Data.Obj_Value.Constant_Reference (I);
                  begin
                     if I > 1 then
                        Put_Char (B, ',');
                     end if;
                     if not Compact then
                        Put_Char (B, ASCII.LF);
                        Put_Indent (B, Depth + 1);
                     end if;
                     if F.Key_Len <= Key_Inline_Max then
                        Put_Escaped_String (B, F.Key_Inline (1 .. F.Key_Len));
                     else
                        Put_Escaped_String (B, To_String (F.Key_Long));
                     end if;
                     if Compact then
                        Put_Char (B, ':');
                     else
                        Put_Str (B, ": ");
                     end if;
                     Put_Value
                       (B       => B,
                        Item    => F.Val,
                        Compact => Compact,
                        Depth   => Depth + 1);
                  end;
               end loop;
               if not Compact then
                  Put_Char (B, ASCII.LF);
                  Put_Indent (B, Depth);
               end if;
               Put_Char (B, '}');
            end;
      end case;
   end Put_Value;

   ----------------------
   -- Serialize_String --
   ----------------------

   function Serialize_String
     (Item    : JSON_Value;
      Compact : Boolean := True) return UTF8_String
   is
      B : Out_Buffer;
   begin
      Put_Value (B => B, Item => Item, Compact => Compact, Depth => 0);
      if B.Heap = null then
         return B.Stack (1 .. B.Len);
      else
         return B.Heap (1 .. B.Len);
      end if;
   end Serialize_String;

   ---------------
   -- Serialize --
   ---------------

   function Serialize
     (Item    : JSON_Value;
      Compact : Boolean := True) return UTF8_Unbounded_String
   is
      B : Out_Buffer;
   begin
      Put_Value (B => B, Item => Item, Compact => Compact, Depth => 0);
      if B.Heap = null then
         return To_Unbounded_String (B.Stack (1 .. B.Len));
      else
         return To_Unbounded_String (B.Heap (1 .. B.Len));
      end if;
   end Serialize;

end Ada_JSON.Serializer;
