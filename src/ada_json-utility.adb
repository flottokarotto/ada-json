--  SPDX-License-Identifier: 0BSD

with Ada_JSON.Parser;

package body Ada_JSON.Utility is

   use Ada.Strings.Unbounded;
   use type Interfaces.Unsigned_32;

   Hex_Digits : constant String := "0123456789ABCDEF";

   procedure Append_Hex4
     (Buf   : in out Unbounded_String;
      Value : Interfaces.Unsigned_32);

   procedure Append_ASCII_Escape
     (Buf : in out Unbounded_String;
      C   : Character);

   function Escape_Internal
     (Text             : UTF8_String;
      Escape_Non_ASCII : Boolean) return UTF8_Unbounded_String;

   -----------------
   -- Append_Hex4 --
   -----------------

   procedure Append_Hex4
     (Buf   : in out Unbounded_String;
      Value : Interfaces.Unsigned_32)
   is
      use Interfaces;
   begin
      Append (Buf, "\u");
      Append
        (Buf,
         Hex_Digits (Natural (Shift_Right (Value, 12) and 16#F#) + 1));
      Append
        (Buf,
         Hex_Digits (Natural (Shift_Right (Value, 8) and 16#F#) + 1));
      Append
        (Buf,
         Hex_Digits (Natural (Shift_Right (Value, 4) and 16#F#) + 1));
      Append (Buf, Hex_Digits (Natural (Value and 16#F#) + 1));
   end Append_Hex4;

   -------------------------
   -- Append_ASCII_Escape --
   -------------------------

   procedure Append_ASCII_Escape
     (Buf : in out Unbounded_String;
      C   : Character)
   is
      Code : Natural;
   begin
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
            Append (Buf, "\u00");
            Append (Buf, Hex_Digits (Code / 16 + 1));
            Append (Buf, Hex_Digits (Code mod 16 + 1));
      end case;
   end Append_ASCII_Escape;

   ---------------------
   -- Escape_Internal --
   ---------------------

   function Escape_Internal
     (Text             : UTF8_String;
      Escape_Non_ASCII : Boolean) return UTF8_Unbounded_String
   is
      use Interfaces;
      Buf         : Unbounded_String;
      I           : Integer := Text'First;
      Chunk_Start : Integer := Text'First;
      C           : Character;
      B1          : Natural;
      B2          : Natural;
      B3          : Natural;
      B4          : Natural;
      CP          : Unsigned_32;

      function Is_Cont (X : Natural) return Boolean is
        (X in 16#80# .. 16#BF#);
   begin
      if not Escape_Non_ASCII then
         Validate_UTF8 (Text);
      end if;
      Append (Buf, '"');
      while I <= Text'Last loop
         C := Text (I);
         if C = '"' or else C = '\' or else Character'Pos (C) < 16#20# then
            if I > Chunk_Start then
               Append (Buf, Text (Chunk_Start .. I - 1));
            end if;
            Append_ASCII_Escape (Buf, C);
            I := I + 1;
            Chunk_Start := I;
         elsif Escape_Non_ASCII and then Character'Pos (C) >= 16#80# then
            if I > Chunk_Start then
               Append (Buf, Text (Chunk_Start .. I - 1));
            end if;
            B1 := Character'Pos (C);
            if B1 in 16#C2# .. 16#DF# then
               if I + 1 > Text'Last then
                  raise Invalid_JSON_Stream
                    with "Invalid UTF-8 sequence in string";
               end if;
               B2 := Character'Pos (Text (I + 1));
               if not Is_Cont (B2) then
                  raise Invalid_JSON_Stream
                    with "Invalid UTF-8 sequence in string";
               end if;
               CP :=
                 Shift_Left (Unsigned_32 (B1) and 16#1F#, 6)
                 or (Unsigned_32 (B2) and 16#3F#);
               Append_Hex4 (Buf, CP);
               I := I + 2;
            elsif B1 in 16#E0# .. 16#EF# then
               if I + 2 > Text'Last then
                  raise Invalid_JSON_Stream
                    with "Invalid UTF-8 sequence in string";
               end if;
               B2 := Character'Pos (Text (I + 1));
               B3 := Character'Pos (Text (I + 2));
               if not Is_Cont (B3)
                 or else (B1 = 16#E0# and then B2 not in 16#A0# .. 16#BF#)
                 or else (B1 = 16#ED# and then B2 not in 16#80# .. 16#9F#)
                 or else (B1 /= 16#E0#
                          and then B1 /= 16#ED#
                          and then not Is_Cont (B2))
               then
                  raise Invalid_JSON_Stream
                    with "Invalid UTF-8 sequence in string";
               end if;
               CP :=
                 Shift_Left (Unsigned_32 (B1) and 16#0F#, 12)
                 or Shift_Left (Unsigned_32 (B2) and 16#3F#, 6)
                 or (Unsigned_32 (B3) and 16#3F#);
               Append_Hex4 (Buf, CP);
               I := I + 3;
            elsif B1 in 16#F0# .. 16#F4# then
               if I + 3 > Text'Last then
                  raise Invalid_JSON_Stream
                    with "Invalid UTF-8 sequence in string";
               end if;
               B2 := Character'Pos (Text (I + 1));
               B3 := Character'Pos (Text (I + 2));
               B4 := Character'Pos (Text (I + 3));
               if not Is_Cont (B3)
                 or else not Is_Cont (B4)
                 or else (B1 = 16#F0# and then B2 not in 16#90# .. 16#BF#)
                 or else (B1 = 16#F4# and then B2 not in 16#80# .. 16#8F#)
                 or else (B1 in 16#F1# .. 16#F3# and then not Is_Cont (B2))
               then
                  raise Invalid_JSON_Stream
                    with "Invalid UTF-8 sequence in string";
               end if;
               CP :=
                 Shift_Left (Unsigned_32 (B1) and 16#07#, 18)
                 or Shift_Left (Unsigned_32 (B2) and 16#3F#, 12)
                 or Shift_Left (Unsigned_32 (B3) and 16#3F#, 6)
                 or (Unsigned_32 (B4) and 16#3F#);
               CP := CP - 16#10000#;
               Append_Hex4 (Buf, 16#D800# + Shift_Right (CP, 10));
               Append_Hex4 (Buf, 16#DC00# + (CP and 16#3FF#));
               I := I + 4;
            else
               raise Invalid_JSON_Stream
                 with "Invalid UTF-8 sequence in string";
            end if;
            Chunk_Start := I;
         else
            I := I + 1;
         end if;
      end loop;

      if Chunk_Start <= Text'Last then
         Append (Buf, Text (Chunk_Start .. Text'Last));
      end if;
      Append (Buf, '"');
      return Buf;
   end Escape_Internal;

   -------------------
   -- Escape_String --
   -------------------

   function Escape_String (Text : UTF8_String) return UTF8_Unbounded_String is
   begin
      return Escape_Internal (Text, Escape_Non_ASCII => False);
   end Escape_String;

   function Escape_String (Text : UTF8_String) return UTF8_String is
   begin
      return To_String (Escape_Internal (Text, Escape_Non_ASCII => False));
   end Escape_String;

   -----------------------------
   -- Escape_Non_ASCII_String --
   -----------------------------

   function Escape_Non_ASCII_String
     (Text : UTF8_String) return UTF8_Unbounded_String is
   begin
      return Escape_Internal (Text, Escape_Non_ASCII => True);
   end Escape_Non_ASCII_String;

   function Escape_Non_ASCII_String (Text : UTF8_String) return UTF8_String is
   begin
      return To_String (Escape_Internal (Text, Escape_Non_ASCII => True));
   end Escape_Non_ASCII_String;

   ----------------------
   -- Un_Escape_String --
   ----------------------

   function Un_Escape_String
     (Text : UTF8_String) return UTF8_Unbounded_String
   is
      Res : constant Read_Result := Ada_JSON.Parser.Parse (Text);
   begin
      if not Res.Success then
         raise Invalid_JSON_Stream with Format_Parsing_Error (Res.Error);
      end if;
      if Res.Value.Kind /= JSON_String_Type then
         raise Invalid_JSON_Stream with "Expected JSON string literal";
      end if;
      return Res.Value.Get;
   end Un_Escape_String;

   function Un_Escape_String (Text : UTF8_String) return UTF8_String is
   begin
      return To_String (UTF8_Unbounded_String'(Un_Escape_String (Text)));
   end Un_Escape_String;

   function Un_Escape_String
     (Text : UTF8_String;
      Low  : Positive;
      High : Natural) return UTF8_Unbounded_String is
   begin
      if Low > High or else Low < Text'First or else High > Text'Last then
         raise Invalid_JSON_Stream with "Invalid string slice bounds";
      end if;
      return Un_Escape_String (Text (Low .. High));
   end Un_Escape_String;

end Ada_JSON.Utility;
